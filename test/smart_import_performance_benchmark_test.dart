import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/smart_import/smart_import_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/backup_service.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/domain/smart_import/import_document.dart';
import 'package:life_manager/domain/smart_import/import_plan.dart';
import 'package:life_manager/domain/smart_import/todorbit_v1.dart';
import 'package:path/path.dart' as path;

import '../tools/smart_import/fixtures.dart';

void main() {
  for (final (count, sample) in [
    for (final count in [25, 100, 250])
      for (var sample = 1; sample <= 3; sample++) (count, sample),
    for (final count in [500, 1000, 5000]) (count, 1),
  ]) {
    test('course benchmark $count rows sample $sample', () async {
      const seed = 42;
      final fixture = courseFixture(items: count, seed: seed);
      final root = await Directory.systemTemp.createTemp(
        'todorbit-import-bench-',
      );
      addTearDown(() => root.delete(recursive: true));
      final input = File(path.join(root.path, 'course.todorbit'));
      await input.writeAsBytes(fixture.bytes);
      final measurements = <String, Object?>{};
      final watch = Stopwatch();
      T measure<T>(String name, T Function() operation) {
        watch
          ..reset()
          ..start();
        try {
          return operation();
        } finally {
          watch.stop();
          measurements[name] = watch.elapsedMicroseconds;
        }
      }

      Future<T> measureAsync<T>(
        String name,
        Future<T> Function() operation,
      ) async {
        watch
          ..reset()
          ..start();
        try {
          return await operation();
        } finally {
          watch.stop();
          measurements[name] = watch.elapsedMicroseconds;
        }
      }

      final bytes = await measureAsync('fileRead', input.readAsBytes);
      ImportDocument parse() =>
          measure('parseAndNormalize', () => decodeTodorbit(bytes));
      if (count > 250) {
        expect(
          parse,
          throwsA(
            isA<TodorbitFileException>().having(
              (error) => error.problem,
              'problem',
              TodorbitFileProblem.limit,
            ),
          ),
        );
      } else {
        final document = parse();
        expect(document.rows, hasLength(count));
        final plan = measure(
          'domainValidation',
          () => ImportValidator.plan(ImportContent(document)),
        );
        expect(plan.canApply, isTrue);

        final file = File(path.join(root.path, 'workspace.sqlite'));
        final db = await AppDatabase.open(file);
        addTearDown(db.close);
        final repository = LifeRepository(db);
        await repository.tasks(); // Exclude lazy database initialization.
        final controller = SmartImportController(
          repository: repository,
          backup: BackupService(file),
          refreshAfterCommit: () async {},
        );
        addTearDown(controller.dispose);
        final initial = await measureAsync(
          'createAndPersistDraft',
          () => controller.create(document),
        );
        final edited = await controller.edit(initial.draft!.revision, (edits) {
          edits.updateFields(2, {'title': 'Revised section'});
        });
        final undone = await measureAsync(
          'undoAndPersist',
          () => controller.undo(edited.draft!.revision),
        );
        final redone = await measureAsync(
          'redoAndPersist',
          () => controller.redo(undone.draft!.revision),
        );
        final recovered = await measureAsync(
          'recoverDraft',
          controller.recover,
        );
        expect(recovered.draft?.revision, redone.draft!.revision);
        final reviewed = await measureAsync(
          'databaseReview',
          () => controller.review(redone.draft!.revision),
        );
        final draft = redone.draft!;
        final committed = await measureAsync(
          'applyTransaction',
          () => repository.commitConfirmedImport(
            draft.id,
            reviewed.plan.digest,
            draft.content,
          ),
        );
        expect(committed.receipt.created, hasLength(count));
      }
      stdout.writeln(
        jsonEncode({
          'kind': 'smart-import-host-benchmark',
          'hash': sha256.convert(bytes).toString(),
          'items': count,
          'seed': seed,
          'sample': sample,
          'fixtureBytes': bytes.length,
          'outcome': fixture.outcome,
          'microseconds': measurements,
          'cumulativeHostProcessMaxRssBytes': ProcessInfo.maxRss,
        }),
      );
    });
  }
}
