import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/smart_import/smart_import_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/backup_service.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/data/smart_import/import_draft_store.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/domain/smart_import/import_document.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  late AppDatabase database;
  late LifeRepository repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = LifeRepository(database);
  });

  tearDown(() async => database.close());

  test(
    'Smart Import creates a reviewed graph once and preserves draft edits',
    () async {
      repository = LifeRepository(
        database,
        taskClock: () => DateTime.utc(2026, 12, 1),
      );
      final profile = await Directory.systemTemp.createTemp('todorbit-import-');
      addTearDown(() => profile.delete(recursive: true));
      final backup = BackupService(File('${profile.path}/workspace.sqlite'));
      var refreshes = 0;
      SmartImportController controller() => SmartImportController(
        repository: repository,
        backup: backup,
        refreshAfterCommit: () async {
          refreshes++;
        },
      );
      final original = controller();
      addTearDown(original.dispose);
      final opened = await original.create(
        ImportDocument(
          title: 'Study',
          rows: [
            ImportRow(ImportKind.category, 'study', {'title': 'Study'}),
            ImportRow(ImportKind.project, 'course', {
              'title': 'Course',
              'categoryId': 'study',
            }),
            ImportRow(ImportKind.task, 'section', {
              'title': 'Section',
              'projectId': 'course',
            }),
            ImportRow(ImportKind.task, 'lecture', {
              'title': 'Lecture',
              'parentId': 'section',
              'projectId': 'course',
              'scheduledDay': '2026-12-08',
              'deadline': '2026-12-12',
            }),
            ImportRow(ImportKind.checklist, 'review', {
              'title': 'Review',
              'taskId': 'lecture',
            }),
            ImportRow(ImportKind.checklistItem, 'exercise', {
              'title': 'Exercise',
              'taskId': 'lecture',
              'groupId': 'review',
              'done': true,
            }),
            ImportRow(ImportKind.event, 'class', {
              'title': 'Class',
              'startsAt': '2026-12-08T11:00:00Z',
              'endsAt': '2026-12-08T12:00:00Z',
            }),
          ],
        ),
      );
      final dates = ImportDayRange('2026-12-07', '2026-12-13');
      final edited = await original.edit(opened.draft!.revision, (draft) {
        draft.schedule(
          'slot',
          'lecture',
          DateTime.utc(2026, 12, 8, 12),
          DateTime.utc(2026, 12, 8, 13),
        );
      });
      final undone = await original.undo(edited.draft!.revision);
      expect(
        undone.plan!.unscheduledTasks.map((row) => row.id),
        contains('lecture'),
      );
      final restarted = controller();
      addTearDown(restarted.dispose);
      final recovered = await restarted.recover();
      final redone = await restarted.redo(recovered.draft!.revision);
      expect(redone.plan!.unscheduledTasks.map((row) => row.id), ['section']);
      final comparison = await restarted.readExisting(dates);
      expect(comparison.tasks, isEmpty);
      expect(comparison.events, isEmpty);
      expect(comparison.sessions, isEmpty);
      expect(await repository.tasks(), isEmpty);
      expect(refreshes, 0);

      var accepted = await restarted.review(redone.draft!.revision);
      expect(accepted.plan.diagnostics, isEmpty);
      await repository.addEvent(
        EventDraft(
          title: 'Concurrent commitment',
          startsAt: DateTime.utc(2026, 12, 8, 12, 15),
          endsAt: DateTime.utc(2026, 12, 8, 12, 30),
        ),
      );
      await expectLater(
        restarted.confirm(accepted),
        throwsA(
          isA<ImportApplyRejected>().having(
            (error) => error.code,
            'code',
            'confirm.stale_or_invalid',
          ),
        ),
      );
      expect(await repository.tasks(), isEmpty);
      final resumed = await restarted.resumeForReview();
      accepted = await restarted.review(resumed.draft!.revision);
      expect(
        accepted.plan.diagnostics.map((d) => d.code),
        contains('calendar.overlap_existing'),
      );
      final result = await restarted.confirm(accepted);
      expect(result.replayed, isFalse);
      expect(result.receipt.created, hasLength(8));
      expect((await restarted.confirm(accepted)).replayed, isTrue);
      expect(await repository.tasks(), hasLength(2));
      expect(await repository.taskParents(), {
        result.receipt.created['lecture']!.id:
            result.receipt.created['section']!.id,
      });
      expect((await repository.checklistItems()).single.done, isTrue);
      expect(await repository.sessions(), hasLength(1));
      expect(refreshes, 1);
      final sameSource = await restarted.create(opened.draft!.content.document);
      expect(sameSource.draft!.content.destinations, {
        'study': result.receipt.created['study']!.id,
        'course': result.receipt.created['course']!.id,
      });
      expect(
        sameSource.draft!.content.excluded,
        containsAll(['section', 'lecture', 'class']),
      );
      final repeated = await restarted.review(sameSource.draft!.revision);
      expect(repeated.plan.canApply, isFalse);
      expect(
        repeated.plan.diagnostics.map((d) => d.code),
        contains('selection.empty'),
      );
    },
  );

  test(
    'Smart Import rolls back rows and receipt if access is revoked',
    () async {
      final profile = await Directory.systemTemp.createTemp(
        'todorbit-import-lock-',
      );
      addTearDown(() => profile.delete(recursive: true));
      final controller = SmartImportController(
        repository: repository,
        backup: BackupService(File('${profile.path}/workspace.sqlite')),
        refreshAfterCommit: () async {},
      );
      addTearDown(controller.dispose);
      final opened = await controller.create(
        ImportDocument(
          title: 'Draft',
          rows: [
            ImportRow(ImportKind.task, 'lesson', {'title': 'Lesson'}),
          ],
        ),
      );
      final draft = opened.draft!;
      final reviewed = await controller.review(draft.revision);
      var accessChecks = 0;
      await expectLater(
        repository.commitConfirmedImport(
          draft.id,
          reviewed.plan.digest,
          draft.content,
          requireAccess: () {
            if (++accessChecks == 4) {
              throw const ImportApplyRejected('draft.access_revoked');
            }
          },
        ),
        throwsA(isA<ImportApplyRejected>()),
      );
      expect(accessChecks, 4);
      expect(await repository.tasks(), isEmpty);
      expect(await repository.readImportReceipt(draft.id), isNull);
    },
  );

  test('Smart Import keeps the checkpoint when discard is revoked', () async {
    final profile = await Directory.systemTemp.createTemp(
      'todorbit-draft-lock-',
    );
    addTearDown(() => profile.delete(recursive: true));
    final controller = SmartImportController(
      repository: repository,
      backup: BackupService(File('${profile.path}/workspace.sqlite')),
      refreshAfterCommit: () async {},
    );
    addTearDown(controller.dispose);
    final draft = await controller.create(
      ImportDocument(title: 'Draft', rows: []),
    );
    var accessChecks = 0;
    await expectLater(
      controller.discard(
        requireAccess: () {
          if (++accessChecks == 3) {
            throw const ImportApplyRejected('draft.access_revoked');
          }
        },
      ),
      throwsA(isA<ImportApplyRejected>()),
    );
    expect(accessChecks, 3);
    expect((await controller.recover()).draft?.id, draft.draft?.id);
  });

  test(
    'Smart Import detects a restored backup with a pending attempt',
    () async {
      final profile = await Directory.systemTemp.createTemp(
        'todorbit-import-restore-',
      );
      final file = File('${profile.path}/workspace.sqlite');
      final backup = BackupService(file);
      var active = await AppDatabase.open(file);
      addTearDown(() async {
        await active.close();
        await profile.delete(recursive: true);
      });
      var repo = LifeRepository(active);
      var controller = SmartImportController(
        repository: repo,
        backup: backup,
        refreshAfterCommit: () async {},
      );
      final before = await backup.createBackup(BackupKind.manual);
      var draft = (await controller.create(
        ImportDocument(
          title: 'Restore',
          rows: [
            ImportRow(ImportKind.task, 'task', {'title': 'Restored test'}),
          ],
        ),
      )).draft!;
      final contested = await controller.review(draft.revision);
      await backup.withRestoreFence(() async {
        await expectLater(controller.confirm(contested), throwsStateError);
        await expectLater(
          BackupService(file).scheduleRestore(
            before,
            appSchemaVersion: AppDatabase.currentSchemaVersion,
          ),
          throwsStateError,
        );
      });
      expect(await repo.tasks(), isEmpty);
      expect(await repo.readImportReceipt(draft.id), isNull);
      expect(await backup.hasScheduledRestore(), isFalse);
      expect(controller.current.stage, ImportDraftStage.needsReview);
      draft = (await controller.resumeForReview()).draft!;
      final plan = (await controller.review(draft.revision)).plan;
      await ImportDraftStore(profile).withLock((storage) async {
        final checkpoint = await storage.read();
        await storage.write(checkpoint, draft.markAttempt(plan.digest));
      });
      await repo.commitConfirmedImport(draft.id, plan.digest, draft.content);
      final recoveredCommit = await controller.recover();
      expect(recoveredCommit.receipt!.draftId, draft.id);
      await controller.dispose();
      await backup.scheduleRestore(
        before,
        appSchemaVersion: AppDatabase.currentSchemaVersion,
      );
      await active.close();
      await backup.applyScheduledRestore(
        appSchemaVersion: AppDatabase.currentSchemaVersion,
      );
      active = await AppDatabase.open(file);
      await backup.markRestoreOpened();
      repo = LifeRepository(active);
      controller = SmartImportController(
        repository: repo,
        backup: backup,
        refreshAfterCommit: () async {},
      );
      addTearDown(controller.dispose);
      expect(await repo.readImportReceipt(draft.id), isNull);
      expect((await controller.recover()).stage, ImportDraftStage.needsReview);
      expect(await repo.tasks(), isEmpty);
      final resumed = await controller.resumeForReview();
      expect(resumed.draft!.id, isNot(draft.id));
      final accepted = await controller.review(resumed.draft!.revision);
      await controller.confirm(accepted);
      expect(await repo.tasks(), hasLength(1));
    },
  );

  test('Smart Import validates civil dates and offset instants separately', () {
    expect(parseImportDay('2011-12-30'), DateTime.utc(2011, 12, 30));
    expect(parseImportDay('2026-02-29'), isNull);
    expect(parseImportInstant('2026-11-01T01:30:00'), isNull);
    final first = parseImportInstant('2026-11-01T01:30:00-04:00')!;
    final second = parseImportInstant('2026-11-01T01:30:00-05:00')!;
    expect(second.difference(first), const Duration(hours: 1));
    expect(
      parseImportInstant('2026-11-01T23:30:00-04:00'),
      DateTime.utc(2026, 11, 2, 3, 30),
    );
  });

  test('task lifecycle persists through queries', () async {
    final category = await repository.addCategory('University');
    final project = await repository.addProject(category.id, 'Thesis');
    final task = await repository.addTask(
      TaskDraft(
        title: '  Draft outline  ',
        categoryId: category.id,
        projectId: project.id,
        scheduledDate: '2026-10-16',
        deadlineDate: '2026-10-20',
      ),
    );
    expect(task.title, 'Draft outline');
    expect(task.scheduledDate, '2026-10-16');
    expect(task.deadlineDate, '2026-10-20');
    expect(task.status, TaskStatus.notStarted);

    await repository.setComplete(task, true);
    final completed = (await repository.tasks()).single;
    expect(completed.status, TaskStatus.completed);
    expect(completed.completedAt, isNotNull);

    await repository.setComplete(completed, false);
    final reopened = (await repository.tasks()).single;
    expect(reopened.status, TaskStatus.notStarted);
    expect(reopened.completedAt, isNull);

    await repository.updateTask(
      reopened,
      TaskDraft(
        title: 'Write first draft',
        notes: 'Chapter one',
        categoryId: category.id,
        projectId: project.id,
        deadlineDate: '2026-10-20',
        priority: 3,
      ),
    );
    final edited = (await repository.tasks()).single;
    expect(edited.title, 'Write first draft');
    expect(edited.notes, 'Chapter one');
    expect(edited.scheduledDate, isNull);
    expect(edited.deadlineDate, '2026-10-20');

    await repository.deleteTask(edited.id);
    expect(await repository.tasks(), isEmpty);
  });

  test('rejects invalid project/category association', () async {
    final first = await repository.addCategory('Personal');
    final second = await repository.addCategory('Work');
    final project = await repository.addProject(first.id, 'Home');
    await expectLater(
      repository.addTask(
        TaskDraft(
          title: 'Bad association',
          categoryId: second.id,
          projectId: project.id,
        ),
      ),
      throwsArgumentError,
    );
    expect(await repository.tasks(), isEmpty);
  });

  test('stale completion cannot overwrite a later task edit', () async {
    final stale = await repository.addTask(const TaskDraft(title: 'Original'));
    await repository.updateTask(stale, const TaskDraft(title: 'Edited'));
    await expectLater(repository.setComplete(stale, true), throwsStateError);
    final current = (await repository.tasks()).single;
    expect(current.title, 'Edited');
    expect(current.status, TaskStatus.notStarted);
    expect(current.completedAt, isNull);
  });

  test('task survives database close and reopen', () async {
    await database.close();
    final directory = await Directory.systemTemp.createTemp(
      'life_manager_test_',
    );
    final file = File('${directory.path}${Platform.pathSeparator}app.sqlite');
    final first = AppDatabase(NativeDatabase(file));
    try {
      await LifeRepository(first)
          .addTask(const TaskDraft(title: 'Persistent task'));
      await first.close();
      final second = AppDatabase(NativeDatabase(file));
      try {
        final tasks = await LifeRepository(second).tasks();
        expect(tasks.single.title, 'Persistent task');
      } finally {
        await second.close();
      }
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('fixed events can be created, edited, and deleted', () async {
    final start = DateTime.utc(2026, 10, 16, 8);
    final event = await repository.addEvent(
      EventDraft(
        title: 'Lecture',
        startsAt: start,
        endsAt: start.add(const Duration(hours: 2)),
      ),
    );
    expect((await repository.events()).single.title, 'Lecture');
    expect((await repository.events()).single.startsAt, start);
    await repository.updateEvent(
      event,
      EventDraft(
        title: 'Lab',
        startsAt: start.add(const Duration(days: 1)),
        endsAt: start.add(const Duration(days: 1, hours: 2)),
      ),
    );
    expect((await repository.events()).single.title, 'Lab');
    await repository.deleteEvent(event.id);
    expect(await repository.events(), isEmpty);
  });

  test('session outcomes do not complete their parent task', () async {
    final task = await repository.addTask(const TaskDraft(title: 'Study'));
    final start = DateTime.utc(2026, 10, 17, 9);
    final session = await repository.addSession(
      SessionDraft(
        taskId: task.id,
        startsAt: start,
        endsAt: start.add(const Duration(hours: 1)),
      ),
    );
    expect(session.outcome, SessionOutcome.upcoming);
    await repository.updateSession(
      session,
      SessionDraft(
        taskId: task.id,
        startsAt: start,
        endsAt: start.add(const Duration(hours: 1)),
        outcome: SessionOutcome.completed,
      ),
    );
    expect(
      (await repository.sessions()).single.outcome,
      SessionOutcome.completed,
    );
    expect((await repository.tasks()).single.status, TaskStatus.notStarted);
    await repository.setComplete(task, true);
    expect(
      (await repository.sessions()).single.outcome,
      SessionOutcome.completed,
    );
  });

  test(
    'elapsed upcoming session asks for confirmation, not auto-missed',
    () async {
      final task = await repository.addTask(const TaskDraft(title: 'Review'));
      final session = await repository.addSession(
        SessionDraft(
          taskId: task.id,
          startsAt: DateTime.utc(2020, 1, 1),
          endsAt: DateTime.utc(2020, 1, 1, 1),
        ),
      );
      expect(session.needsConfirmation, isTrue);
      expect(session.outcome, SessionOutcome.upcoming);
    },
  );

  test('schema migration preserves v1 tasks', () async {
    await database.close();
    final directory = await Directory.systemTemp.createTemp(
      'life_manager_migration_',
    );
    final file = File('${directory.path}${Platform.pathSeparator}app.sqlite');
    final legacy = sqlite.sqlite3.open(file.path);
    legacy.execute('''
      CREATE TABLE tasks (
        id TEXT PRIMARY KEY, title TEXT NOT NULL, notes TEXT NOT NULL,
        status TEXT NOT NULL, priority INTEGER NOT NULL, category_id TEXT,
        project_id TEXT, scheduled_date TEXT, deadline_date TEXT,
        created_at TEXT NOT NULL, updated_at TEXT NOT NULL, completed_at TEXT
      )
    ''');
    legacy.execute('''
      INSERT INTO tasks VALUES(
        'legacy-id','Keep me','','notStarted',0,NULL,NULL,NULL,NULL,
        '2026-10-16T00:00:00.000Z','2026-10-16T00:00:00.000Z',NULL
      )
    ''');
    legacy.execute('PRAGMA user_version = 1');
    legacy.close();
    final migrated = AppDatabase(NativeDatabase(file));
    try {
      expect((await LifeRepository(migrated).tasks()).single.title, 'Keep me');
      expect(await LifeRepository(migrated).events(), isEmpty);
      await LifeRepository(migrated).addEvent(
        EventDraft(
          title: 'After migration',
          startsAt: DateTime.utc(2026, 10, 17),
          endsAt: DateTime.utc(2026, 10, 17, 1),
        ),
      );
      expect(
        (await LifeRepository(migrated).events()).single.title,
        'After migration',
      );
    } finally {
      await migrated.close();
      await directory.delete(recursive: true);
    }
  });
}
