import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/isolate.dart';
import 'package:drift/native.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/smart_import/smart_import_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/backup_service.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/data/smart_import/import_draft_store.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/domain/smart_import/import_document.dart';
import 'package:life_manager/domain/smart_import/todorbit_v1.dart';
import 'package:path/path.dart' as path;
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../tools/smart_import/fixtures.dart';
import 'support/sqlite_snapshot.dart';

class _SyncFinalizationBarrier extends QueryInterceptor {
  final reached = Completer<void>();
  final proceed = Completer<void>();
  bool armed = false;

  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    await super.runCustom(executor, statement, args);
    if (armed &&
        statement ==
            'UPDATE sync_capture_context SET mutation_group=NULL WHERE id=1') {
      armed = false;
      reached.complete();
      await proceed.future;
    }
  }
}

void main() {
  late File file;
  late AppDatabase db;
  late LifeRepository repository;
  late BackupService backup;
  late SmartImportController controller;
  late ImportDocument document;
  late String existingId;
  late int refreshes;

  setUp(() async {
    final root = await Directory.systemTemp.createTemp('todorbit-apply-');
    addTearDown(() => root.delete(recursive: true));
    file = File(path.join(root.path, 'workspace.sqlite'));
    db = await AppDatabase.open(file);
    addTearDown(() => db.close());
    repository = LifeRepository(db);
    backup = BackupService(file);
    refreshes = 0;
    controller = SmartImportController(
      repository: repository,
      backup: backup,
      refreshAfterCommit: () async {
        refreshes++;
      },
    );
    addTearDown(controller.dispose);
    existingId = (await repository.addTask(
      const TaskDraft(title: 'Existing reading'),
    )).id;
    document = decodeTodorbit(courseFixture(items: 25, seed: 42).bytes);
  });

  Future<void> activateCapture() async {
    await repository.activateSyncCapture(
      workspaceId: 'b08c9595-3b39-4c33-9914-591eb469ed81',
      accountId: 'disposable-account',
      deviceId: 'c07545ea-63c2-46e6-b84e-205a11e9ed42',
      recovery: backup,
    );
  }

  test(
    'draft lifecycle leaves all live tables and Sync state unchanged',
    () async {
      await activateCapture();
      final baseline = snapshotDatabase(file);
      final opened = await controller.create(document);
      final draft = opened.draft!;
      expect(snapshotDatabase(file), baseline);
      await expectLater(controller.create(document), throwsStateError);
      final edited = await controller.edit(draft.revision, (edits) {
        edits.schedule(
          'extra',
          'section_1',
          DateTime.utc(2099, 4, 1, 10),
          DateTime.utc(2099, 4, 1, 11),
        );
      });
      expect(edited.plan!.rows.map((row) => row.id), contains('extra'));
      expect(snapshotDatabase(file), baseline);
      final undone = await controller.undo(edited.draft!.revision);
      expect(undone.plan!.rows.map((row) => row.id), isNot(contains('extra')));
      expect(snapshotDatabase(file), baseline);
      final redone = await controller.redo(undone.draft!.revision);
      expect(redone.plan!.rows.map((row) => row.id), contains('extra'));
      expect(snapshotDatabase(file), baseline);
      final recovered = await controller.recover();
      expect(recovered.draft!.id, draft.id);
      expect(recovered.draft!.revision, redone.draft!.revision);
      expect(recovered.plan!.rows.map((row) => row.id), contains('extra'));
      expect(
        (await controller.review(redone.draft!.revision)).plan.canApply,
        isTrue,
      );
      expect(snapshotDatabase(file), baseline);
      await controller.discard();
      expect((await controller.recover()).stage, ImportDraftStage.empty);
      expect(snapshotDatabase(file), baseline);
      expect(refreshes, 0);
    },
  );

  test('access revocation prevents publishing a staged checkpoint', () async {
    final baseline = snapshotDatabase(file);
    final staged = File(
      path.join(file.parent.path, 'smart_import', 'draft.tmp'),
    );
    var reachedPublication = false;
    await expectLater(
      controller.create(
        document,
        requireAccess: () {
          if (staged.existsSync()) {
            reachedPublication = true;
            throw const ImportApplyRejected('draft.access_revoked');
          }
        },
      ),
      throwsA(isA<ImportApplyRejected>()),
    );
    expect(reachedPublication, isTrue);
    expect((await controller.recover()).stage, ImportDraftStage.empty);
    expect(snapshotDatabase(file), baseline);
    expect(refreshes, 0);
  });

  for (final (scenario, damaged) in [
    ('truncated', '{"version":'),
    ('incompatible', '{"version":999}'),
  ]) {
    test(
      '$scenario checkpoint requires explicit prior-slot recovery',
      () async {
        final baseline = snapshotDatabase(file);
        final open = (await controller.create(document)).draft!;
        await controller.edit(open.revision, (edits) {
          edits.updateMetadata(title: 'Later title', sourceUrl: null);
        });
        final newer = File(
          path.join(file.parent.path, 'smart_import', 'draft-0.json'),
        );
        expect(newer.existsSync(), isTrue);
        await newer.writeAsString(damaged, flush: true);
        await expectLater(
          controller.recover(),
          throwsA(isA<ImportDraftDamaged>()),
        );
        final recovered = await controller.resumeForReview(
          recoverPrevious: true,
        );
        expect(recovered.draft!.id, open.id);
        expect(recovered.draft!.content.document.title, document.title);
        expect(snapshotDatabase(file), baseline);
        expect(refreshes, 0);
      },
    );
  }

  test('a guarded Apply refuses a nested Sync snapshot transaction', () async {
    final draft = (await controller.create(document)).draft!;
    final before = snapshotDatabase(file);
    final review = await repository.reviewImport(draft.content);
    await expectLater(
      db.readSyncSnapshot(
        () => repository.commitConfirmedImport(
          draft.id,
          review.digest,
          draft.content,
          requireAccess: () {},
        ),
      ),
      throwsStateError,
    );
    expect(snapshotDatabase(file), before);
  });

  test('revocation during Sync finalization rolls back Apply', () async {
    await activateCapture();
    final draft = (await controller.create(document)).draft!;
    final barrier = _SyncFinalizationBarrier();
    await db.close();
    db = AppDatabase(
      NativeDatabase.createInBackground(file).interceptWith(barrier),
    );
    final guardedRepo = LifeRepository(db);
    final plan = await guardedRepo.reviewImport(draft.content);
    expect(plan.capturesSync, isTrue);
    final baseline = snapshotDatabase(file);
    var allowed = true;
    barrier.armed = true;
    final commit = guardedRepo.commitConfirmedImport(
      draft.id,
      plan.digest,
      draft.content,
      requireAccess: () {
        if (!allowed) throw const ImportApplyRejected('draft.access_revoked');
      },
    );
    final rejected = expectLater(
      commit,
      throwsA(
        isA<ImportApplyRejected>().having(
          (error) => error.code,
          'code',
          'draft.access_revoked',
        ),
      ),
    );
    try {
      await barrier.reached.future.timeout(const Duration(seconds: 10));
      allowed = false;
    } finally {
      barrier.proceed.complete();
    }
    await rejected;
    expect(snapshotDatabase(file), baseline);
    expect(await guardedRepo.readImportReceipt(draft.id), isNull);
  });

  test('review distinguishes imported overlaps from blockers', () async {
    final mixed = decodeTodorbit(importCorpus(42)['mixed']!.bytes);
    final review = await repository.reviewImport(ImportContent(mixed));
    expect(review.canApply, isTrue);
    expect(
      review.diagnostics.map((issue) => issue.code),
      contains('calendar.overlap_proposed'),
    );
  });

  for (final (table, stage) in [
    ('tasks', 'entity-create'),
    ('sync_journal', 'sync-capture'),
    ('smart_import_receipts', 'receipt-insert'),
  ]) {
    test('$stage injected failure rolls back all persisted state', () async {
      await activateCapture();
      final draft = (await controller.create(document)).draft!;
      final review = await controller.review(draft.revision);
      expect(review.plan.capturesSync, isTrue);
      final baseline = snapshotDatabase(file);
      await db.customStatement("""
        CREATE TRIGGER import_test_failure BEFORE INSERT ON $table
        BEGIN SELECT RAISE(ABORT, 'injected-$stage'); END
      """);
      try {
        await expectLater(
          repository.commitConfirmedImport(
            draft.id,
            review.plan.digest,
            draft.content,
          ),
          throwsA(
            isA<DriftRemoteException>().having(
              (error) => (error.remoteCause as sqlite.SqliteException).message,
              'injected stage',
              contains('injected-$stage'),
            ),
          ),
        );
        expect(snapshotDatabase(file), baseline);
        expect(refreshes, 0);
      } finally {
        await db.customStatement('DROP TRIGGER import_test_failure');
      }
      final results = await Future.wait([
        for (var i = 0; i < 2; i++)
          repository.commitConfirmedImport(
            draft.id,
            review.plan.digest,
            draft.content,
          ),
      ]);
      expect(
        results.map((result) => result.replayed),
        unorderedEquals([false, true]),
      );
      expect(results.first.receipt.created, hasLength(25));
      expect(
        results.first.receipt.created.keys,
        results.last.receipt.created.keys,
      );
      final records = await repository.tasks();
      expect(
        records.singleWhere((task) => task.id == existingId).title,
        'Existing reading',
      );
      final committed = snapshotDatabase(file);
      expect(committed['smart_import_receipts'], hasLength(1));
      expect(
        committed['sync_journal']!.length,
        greaterThan(baseline['sync_journal']!.length),
      );
      expect(
        committed['sync_journal']!.join(),
        isNot(contains('smart_import_receipts')),
      );
      await repository.commitConfirmedImport(
        draft.id,
        review.plan.digest,
        draft.content,
      );
      expect(snapshotDatabase(file), committed);
    });
  }
}
