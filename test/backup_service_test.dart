import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/backup_service.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/data/migration_gate.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/domain/task_resources.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'support/legacy_sync_fixture.dart';

void main() {
  test(
    'update handoff reserves backups until exit or failed preflight',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'todorbit-exit-fence-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/life.sqlite');
      final database = AppDatabase(NativeDatabase(file));
      await LifeRepository(database).addTask(const TaskDraft(title: 'Keep me'));
      await database.close();
      final backup = BackupService(file);
      final destination = File('${directory.path}/export.sqlite');
      final busy = isA<StateError>().having(
        (error) => error.message,
        'message',
        'Todorbit is closing to install an update.',
      );
      final companionFailure = StateError('Companion unavailable');
      await expectLater(
        backup.withUpdateExitFence(() async {
          await expectLater(backup.exportTo(destination), throwsA(busy));
          expect(await destination.exists(), isFalse);
          throw companionFailure;
        }),
        throwsA(same(companionFailure)),
      );
      await backup.exportTo(destination);
      expect(await destination.exists(), isTrue);

      await backup.withUpdateExitFence(() async {});
      await expectLater(backup.createBackup(BackupKind.manual), throwsA(busy));
      await expectLater(backup.withRestoreFence(() async {}), throwsA(busy));
    },
  );

  test(
    'incomplete v20/v21 reminder schema is rejected without replacement',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'todorbit-incomplete-',
      );
      final file = File('${directory.path}/life.sqlite');
      try {
        final database = AppDatabase(NativeDatabase(file));
        await LifeRepository(database)
            .addTask(const TaskDraft(title: 'Keep me'));
        await database.close();
        final raw = sqlite.sqlite3.open(file.path);
        raw.execute('DROP TABLE event_reminder_deliveries');
        raw.close();
        for (final version in [20, 21]) {
          final source = sqlite.sqlite3.open(file.path);
          source.execute('PRAGMA user_version=$version');
          source.close();
          await expectLater(
            BackupService(file).createBackup(BackupKind.manual),
            throwsStateError,
          );
          final verify = sqlite.sqlite3.open(file.path);
          try {
            expect(
              verify.select('SELECT title FROM tasks').single['title'],
              'Keep me',
            );
            expect(verify.userVersion, version);
          } finally {
            verify.close();
          }
          expect(await BackupService(file).list(), isEmpty);
        }
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('snapshot includes event detail catalog and inherited colors', () async {
    final directory = await Directory.systemTemp.createTemp(
      'todorbit-event-backup-',
    );
    final file = File('${directory.path}/life.sqlite');
    final database = AppDatabase(NativeDatabase(file));
    try {
      final repo = LifeRepository(database);
      final category = await repo.addCategory('Meetings');
      await repo.setCategoryEventColor(category.id, 0xFF123456);
      final type = await repo.addEventDetailType('Organizer');
      await repo.addEvent(
        EventDraft(
          title: 'Review',
          startsAt: DateTime(2026, 10, 25, 9),
          endsAt: DateTime(2026, 10, 25, 10),
          categoryId: category.id,
          details: [
            EventDetail(typeId: type.id, label: type.name, value: 'Alex'),
          ],
        ),
      );
      final backup = await BackupService(file).createBackup(BackupKind.manual);
      final snapshot = sqlite.sqlite3.open(
        backup.file.path,
        mode: sqlite.OpenMode.readOnly,
      );
      try {
        expect(
          snapshot
              .select('SELECT event_color FROM categories')
              .single['event_color'],
          0xFF123456,
        );
        expect(
          snapshot.select('SELECT name FROM event_detail_types').single['name'],
          'Organizer',
        );
        expect(
          snapshot
              .select('SELECT details_json FROM fixed_events')
              .single['details_json'],
          contains('Alex'),
        );
      } finally {
        snapshot.close();
      }
    } finally {
      await database.close();
      await directory.delete(recursive: true);
    }
  });

  test(
    'snapshot includes WAL data and is independent of later writes',
    () async {
      final directory = await Directory.systemTemp.createTemp('life-backup-');
      final file = File('${directory.path}/life.sqlite');
      final database = AppDatabase(NativeDatabase(file));
      try {
        await database.customStatement('PRAGMA journal_mode=WAL');
        final repository = LifeRepository(database);
        await repository.addTask(const TaskDraft(title: 'Before'));
        final service = BackupService(file);
        final backup = await service.createBackup(BackupKind.manual);
        await repository.addTask(const TaskDraft(title: 'After'));
        final snapshot = sqlite.sqlite3.open(
          backup.file.path,
          mode: sqlite.OpenMode.readOnly,
        );
        try {
          expect(
            snapshot.select('PRAGMA quick_check').single.values.single,
            'ok',
          );
          expect(
            snapshot.select('SELECT title FROM tasks').single['title'],
            'Before',
          );
        } finally {
          snapshot.close();
        }
        expect((await repository.tasks()), hasLength(2));
        expect(
          (await service.list()).single.schemaVersion,
          AppDatabase.currentSchemaVersion,
        );
      } finally {
        await database.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'automatic policy snapshots before upgrade and retains 14 autos',
    () async {
      final directory = await Directory.systemTemp.createTemp('life-backup-');
      final file = File('${directory.path}/life.sqlite');
      final database = AppDatabase(NativeDatabase(file));
      try {
        await LifeRepository(database).addTask(const TaskDraft(title: 'Keep'));
        final service = BackupService(file);
        final first = DateTime.utc(2026, 10, 1);
        final preupgrade = await service.ensureAutomaticBackup(
          appSchemaVersion: AppDatabase.currentSchemaVersion + 1,
          now: first,
        );
        expect(preupgrade?.kind, BackupKind.beforeUpgrade);
        for (var index = 0; index < 16; index++) {
          await service.createBackup(
            BackupKind.automatic,
            now: first.add(Duration(days: index)),
          );
        }
        final records = await service.list();
        expect(
          records.where((item) => item.kind == BackupKind.automatic),
          hasLength(14),
        );
        expect(
          records.where((item) => item.kind == BackupKind.beforeUpgrade),
          hasLength(1),
        );
        expect(
          await service.ensureAutomaticBackup(
            appSchemaVersion: AppDatabase.currentSchemaVersion,
            now: first.add(const Duration(days: 15, hours: 1)),
          ),
          isNull,
        );
      } finally {
        await database.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'clock rollback creates and retains a fresh automatic snapshot',
    () async {
      final directory = await Directory.systemTemp.createTemp('life-backup-');
      final file = File('${directory.path}/life.sqlite');
      final database = AppDatabase(NativeDatabase(file));
      try {
        final repository = LifeRepository(database);
        await repository.addTask(const TaskDraft(title: 'Before rollback'));
        final service = BackupService(file);
        final correctedTime = DateTime.utc(2026, 10, 1);
        final manual = await service.createBackup(
          BackupKind.manual,
          now: correctedTime,
        );
        for (var index = 0; index < BackupService.automaticRetention; index++) {
          await service.createBackup(
            BackupKind.automatic,
            now: correctedTime.add(Duration(days: index + 2)),
          );
        }

        await repository.addTask(const TaskDraft(title: 'After rollback'));
        final backup = await service.ensureAutomaticBackup(
          appSchemaVersion: AppDatabase.currentSchemaVersion,
          now: correctedTime,
        );

        expect(backup, isNotNull);
        final records = await service.list();
        final automatic = records.where(
          (item) => item.kind == BackupKind.automatic,
        );
        expect(automatic, hasLength(BackupService.automaticRetention));
        expect(
          automatic.map((item) => item.file.path),
          contains(backup!.file.path),
        );
        expect(await manual.file.exists(), isTrue);
        final snapshot = sqlite.sqlite3.open(
          backup.file.path,
          mode: sqlite.OpenMode.readOnly,
        );
        try {
          expect(
            snapshot
                .select('SELECT title FROM tasks')
                .map((row) => row['title']),
            unorderedEquals(['Before rollback', 'After rollback']),
          );
        } finally {
          snapshot.close();
        }
        expect(
          await service.ensureAutomaticBackup(
            appSchemaVersion: AppDatabase.currentSchemaVersion,
            now: correctedTime.add(const Duration(hours: 1)),
          ),
          isNull,
        );
        final nextDayBackup = await service.ensureAutomaticBackup(
          appSchemaVersion: AppDatabase.currentSchemaVersion,
          now: correctedTime.add(const Duration(days: 1)),
        );
        expect(nextDayBackup, isNotNull);
        expect(await backup.file.exists(), isTrue);
        expect(await nextDayBackup!.file.exists(), isTrue);
        expect(
          (await service.list()).where(
            (item) => item.kind == BackupKind.automatic,
          ),
          hasLength(BackupService.automaticRetention),
        );
      } finally {
        await database.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test('pre-upgrade snapshot remains at old schema after migration', () async {
    final directory = await Directory.systemTemp.createTemp(
      'life-backup-upgrade-',
    );
    final file = File('${directory.path}/life.sqlite');
    try {
      final initial = AppDatabase(NativeDatabase(file));
      final task = await LifeRepository(initial)
          .addTask(const TaskDraft(title: 'Keep through upgrade'));
      await initial.close();
      final raw = sqlite.sqlite3.open(file.path);
      try {
        stripSyncSchemaForLegacyFixture(raw);
        raw.execute('DROP TABLE saved_views');
        raw.execute('PRAGMA user_version = 11');
      } finally {
        raw.close();
      }
      final service = BackupService(file);
      final snapshot = await service.ensureAutomaticBackup(
        appSchemaVersion: AppDatabase.currentSchemaVersion,
      );
      expect(snapshot?.kind, BackupKind.beforeUpgrade);
      expect(snapshot?.schemaVersion, 11);
      final migrated = AppDatabase(NativeDatabase(file));
      try {
        expect((await LifeRepository(migrated).tasks()).single.id, task.id);
        expect(await LifeRepository(migrated).savedViews(), isEmpty);
      } finally {
        await migrated.close();
      }
      expect((await service.list()).single.schemaVersion, 11);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test(
    'reviewed restore replaces data and preserves a rollback snapshot',
    () async {
      final directory = await Directory.systemTemp.createTemp('life-restore-');
      final file = File('${directory.path}/life.sqlite');
      try {
        final initial = AppDatabase(NativeDatabase(file));
        await initial.customStatement('PRAGMA journal_mode=WAL');
        final repository = LifeRepository(initial);
        final before = await repository.addTask(
          const TaskDraft(title: 'Before'),
        );
        final category = await repository.addCategory('Backup category');
        final project = await repository.addProject(
          category.id,
          'Backup project',
        );
        final group = await repository.addChecklistGroup(
          before.id,
          'Backup checklist',
        );
        await repository.addChecklistItem(
          before.id,
          'Backup item',
          groupId: group.id,
        );
        final originalFile = File('${directory.path}/sentinel.txt');
        await originalFile.writeAsString('backup attachment bytes');
        await repository.attachManagedFile(before.id, originalFile);
        await repository.addExternalResource(
          before.id,
          TaskResourceKind.url,
          'https://example.com',
          label: 'Reference',
        );
        await repository.addEvent(
          EventDraft(
            categoryId: category.id,
            projectId: project.id,
            title: 'Restore sentinel event',
            startsAt: DateTime(2026, 10, 25, 9),
            endsAt: DateTime(2026, 10, 25, 10),
            repeat: const EventRepeat(kind: EventRepeatKind.weekly),
          ),
        );
        final service = BackupService(file);
        final chosen = await service.createBackup(BackupKind.manual);
        final summary = await service.summarize(chosen);
        expect(summary.counts['tasks'], 1);
        expect(summary.counts['events'], 1);
        await repository.addTask(const TaskDraft(title: 'After'));
        await repository.addEvent(
          EventDraft(
            title: 'Later event',
            startsAt: DateTime(2026, 10, 26, 9),
            endsAt: DateTime(2026, 10, 26, 10),
          ),
        );
        await initial.close();
        await service.scheduleRestore(
          chosen,
          appSchemaVersion: AppDatabase.currentSchemaVersion,
        );
        expect(
          await service.pendingRestoreName(),
          chosen.file.uri.pathSegments.last,
        );
        final rollback = await service.applyScheduledRestore(
          appSchemaVersion: AppDatabase.currentSchemaVersion,
        );
        expect(rollback?.kind, BackupKind.beforeRestore);
        expect(await service.pendingRestoreName(), isNull);
        expect(await service.restoreStatus(), isNull);
        final restored = AppDatabase(NativeDatabase(file));
        try {
          expect((await LifeRepository(restored).tasks()).single.id, before.id);
          final events = await LifeRepository(restored).events();
          expect(events.single.title, 'Restore sentinel event');
          expect(events.single.repeat?.kind, EventRepeatKind.weekly);
          expect(events.single.projectId, project.id);
          final restoredRepo = LifeRepository(restored);
          expect((await restoredRepo.checklistGroups()).single.id, group.id);
          expect(
            (await restoredRepo.checklistItems()).single.groupId,
            group.id,
          );
          final resources = await restoredRepo.taskResources(before.id);
          expect(resources, hasLength(2));
          final managed = resources.singleWhere(
            (r) => r.kind == TaskResourceKind.managed,
          );
          expect(
            String.fromCharCodes(
              await restoredRepo.managedAttachmentBytes(managed),
            ),
            'backup attachment bytes',
          );
          expect(await originalFile.readAsString(), 'backup attachment bytes');
        } finally {
          await restored.close();
        }
        await service.markRestoreOpened();
        expect(
          await service.restoreStatus(),
          contains('database opened successfully'),
        );
        final rollbackDb = sqlite.sqlite3.open(
          rollback!.file.path,
          mode: sqlite.OpenMode.readOnly,
        );
        try {
          expect(
            rollbackDb.select('SELECT COUNT(*) AS n FROM tasks').single['n'],
            2,
          );
        } finally {
          rollbackDb.close();
        }
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('schema 27 rejects cross-task checklist membership and incomplete groups before restore', () async {
    final root = await Directory.systemTemp.createTemp(
      'todorbit-bad-group-snapshot-',
    );
    final file = File('${root.path}/live.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    final repo = LifeRepository(db);
    try {
      final first = await repo.addTask(const TaskDraft(title: 'First'));
      final second = await repo.addTask(const TaskDraft(title: 'Second'));
      final group = await repo.addChecklistGroup(first.id, 'Checklist');
      await repo.addChecklistItem(first.id, 'Item', groupId: group.id);
      final service = BackupService(file);
      final snapshot = await service.createBackup(BackupKind.manual);
      final bad = File('${root.path}/bad.sqlite');
      await snapshot.file.copy(bad.path);
      var raw = sqlite.sqlite3.open(bad.path);
      raw.execute('UPDATE task_checklist SET task_id=?', [second.id]);
      raw.close();
      await expectLater(
        service.importSnapshot(
          bad,
          appSchemaVersion: AppDatabase.currentSchemaVersion,
        ),
        throwsStateError,
      );
      expect((await repo.checklistItems()).single.taskId, first.id);
      raw = sqlite.sqlite3.open(bad.path);
      raw.execute('PRAGMA foreign_keys=OFF');
      raw.execute('DROP TABLE task_checklist_groups');
      raw.execute('CREATE TABLE task_checklist_groups(id TEXT PRIMARY KEY)');
      raw.close();
      await expectLater(
        service.importSnapshot(
          bad,
          appSchemaVersion: AppDatabase.currentSchemaVersion,
        ),
        throwsA(anyOf(isA<StateError>(), isA<sqlite.SqliteException>())),
      );
      expect(await service.hasScheduledRestore(), isFalse);
      expect(
        (await repo.tasks()).map((t) => t.title),
        unorderedEquals(['First', 'Second']),
      );
    } finally {
      await db.close();
      await root.delete(recursive: true);
    }
  });

  test(
    'changed scheduled backup is rejected without altering live data',
    () async {
      final directory = await Directory.systemTemp.createTemp('life-restore-');
      final file = File('${directory.path}/life.sqlite');
      try {
        final initial = AppDatabase(NativeDatabase(file));
        final repository = LifeRepository(initial);
        await repository.addTask(const TaskDraft(title: 'Live'));
        final service = BackupService(file);
        final chosen = await service.createBackup(BackupKind.manual);
        await service.scheduleRestore(
          chosen,
          appSchemaVersion: AppDatabase.currentSchemaVersion,
        );
        await chosen.file.writeAsBytes([1], mode: FileMode.append);
        await initial.close();
        await expectLater(
          service.applyScheduledRestore(
            appSchemaVersion: AppDatabase.currentSchemaVersion,
          ),
          throwsStateError,
        );
        expect(await service.pendingRestoreName(), isNotNull);
        final reopened = AppDatabase(NativeDatabase(file));
        try {
          expect((await LifeRepository(reopened).tasks()).single.title, 'Live');
        } finally {
          await reopened.close();
        }
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('same-size backup change is rejected by content digest', () async {
    final directory = await Directory.systemTemp.createTemp(
      'life-restore-hash-',
    );
    final file = File('${directory.path}/life.sqlite');
    try {
      final initial = AppDatabase(NativeDatabase(file));
      await LifeRepository(initial).addTask(const TaskDraft(title: 'Live'));
      final service = BackupService(file);
      final chosen = await service.createBackup(BackupKind.manual);
      await service.scheduleRestore(
        chosen,
        appSchemaVersion: AppDatabase.currentSchemaVersion,
      );
      final oldStat = await chosen.file.stat();
      final altered = sqlite.sqlite3.open(chosen.file.path);
      try {
        altered.execute("UPDATE tasks SET title='Lime' WHERE title='Live'");
      } finally {
        altered.close();
      }
      await chosen.file.setLastModified(oldStat.modified);
      expect((await chosen.file.stat()).size, oldStat.size);
      await initial.close();
      await expectLater(
        service.applyScheduledRestore(
          appSchemaVersion: AppDatabase.currentSchemaVersion,
        ),
        throwsStateError,
      );
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('restore waits for another reader to release the database', () async {
    final directory = await Directory.systemTemp.createTemp(
      'life-restore-lock-',
    );
    final file = File('${directory.path}/life.sqlite');
    try {
      final initial = AppDatabase(NativeDatabase(file));
      await initial.customStatement('PRAGMA journal_mode=WAL');
      final repository = LifeRepository(initial);
      await repository.addTask(const TaskDraft(title: 'Old'));
      final service = BackupService(file);
      final chosen = await service.createBackup(BackupKind.manual);
      await repository.addTask(const TaskDraft(title: 'New'));
      await initial.close();
      final reader = sqlite.sqlite3.open(file.path);
      try {
        reader.execute('BEGIN');
        reader.select('SELECT COUNT(*) FROM tasks');
        await service.scheduleRestore(
          chosen,
          appSchemaVersion: AppDatabase.currentSchemaVersion,
        );
        await expectLater(
          service.applyScheduledRestore(
            appSchemaVersion: AppDatabase.currentSchemaVersion,
          ),
          throwsA(isA<Exception>()),
        );
        expect(await service.pendingRestoreName(), isNotNull);
      } finally {
        reader.close();
      }
      await service.applyScheduledRestore(
        appSchemaVersion: AppDatabase.currentSchemaVersion,
      );
      final restored = AppDatabase(NativeDatabase(file));
      try {
        expect((await LifeRepository(restored).tasks()).single.title, 'Old');
      } finally {
        await restored.close();
      }
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('restored older snapshot migrates forward on reopen', () async {
    final directory = await Directory.systemTemp.createTemp(
      'life-restore-v11-',
    );
    final file = File('${directory.path}/life.sqlite');
    try {
      final initial = AppDatabase(NativeDatabase(file));
      await LifeRepository(initial).addTask(const TaskDraft(title: 'Old'));
      await initial.close();
      final raw = sqlite.sqlite3.open(file.path);
      try {
        stripSyncSchemaForLegacyFixture(raw);
        raw.execute('DROP TABLE saved_views');
        raw.execute('PRAGMA user_version=11');
      } finally {
        raw.close();
      }
      final service = BackupService(file);
      final chosen = await service.createBackup(BackupKind.manual);
      expect(chosen.schemaVersion, 11);
      final migrated = AppDatabase(NativeDatabase(file));
      await LifeRepository(migrated).addTask(const TaskDraft(title: 'New'));
      await migrated.close();
      await service.scheduleRestore(
        chosen,
        appSchemaVersion: AppDatabase.currentSchemaVersion,
      );
      await service.applyScheduledRestore(
        appSchemaVersion: AppDatabase.currentSchemaVersion,
      );
      expect(await MigrationGate.olderSchema(file), 11);
      final reopened = AppDatabase(NativeDatabase(file));
      try {
        expect((await LifeRepository(reopened).tasks()).single.title, 'Old');
        expect(await LifeRepository(reopened).savedViews(), isEmpty);
      } finally {
        await reopened.close();
      }
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test(
    'schema 20 import restores an event and recurrence before migrating',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'todorbit-schema20-restore-',
      );
      final sourceFile = File('${directory.path}/source.sqlite');
      final targetFile = File('${directory.path}/target.sqlite');
      try {
        final source = AppDatabase(NativeDatabase(sourceFile));
        final sourceRepo = LifeRepository(source);
        await sourceRepo.addTask(
          const TaskDraft(title: 'Imported task sentinel'),
        );
        final today = DateTime.now();
        await sourceRepo.addEvent(
          EventDraft(
            title: 'Imported lecture sentinel',
            startsAt: DateTime(today.year, today.month, today.day, 9),
            endsAt: DateTime(today.year, today.month, today.day, 10),
            repeat: const EventRepeat(kind: EventRepeatKind.weekly),
          ),
        );
        await source.close();
        final raw = sqlite.sqlite3.open(sourceFile.path);
        try {
          stripSyncSchemaForLegacyFixture(raw);
          raw.execute('ALTER TABLE fixed_events DROP COLUMN details_json');
          raw.execute('ALTER TABLE categories DROP COLUMN event_color');
          raw.execute('DROP TABLE event_detail_types');
          raw.execute('PRAGMA user_version=20');
        } finally {
          raw.close();
        }

        final current = AppDatabase(NativeDatabase(targetFile));
        await LifeRepository(current)
            .addTask(const TaskDraft(title: 'Current task sentinel'));
        await current.close();
        final service = BackupService(targetFile);
        final imported = await service.importSnapshot(
          sourceFile,
          appSchemaVersion: AppDatabase.currentSchemaVersion,
        );
        expect(imported.schemaVersion, 20);
        await service.scheduleRestore(
          imported,
          appSchemaVersion: AppDatabase.currentSchemaVersion,
        );
        final rollback = await service.applyScheduledRestore(
          appSchemaVersion: AppDatabase.currentSchemaVersion,
        );
        expect(rollback, isNotNull);
        expect(await MigrationGate.olderSchema(targetFile), 20);
        final restored = AppDatabase(NativeDatabase(targetFile));
        try {
          final repository = LifeRepository(restored);
          expect(
            (await repository.tasks()).single.title,
            'Imported task sentinel',
          );
          final event = (await repository.events()).single;
          expect(event.title, 'Imported lecture sentinel');
          expect(event.repeat?.kind, EventRepeatKind.weekly);
          expect(event.details, isEmpty);
        } finally {
          await restored.close();
        }
        expect(await MigrationGate.olderSchema(targetFile), isNull);
        final rollbackDb = sqlite.sqlite3.open(
          rollback!.file.path,
          mode: sqlite.OpenMode.readOnly,
        );
        try {
          expect(
            rollbackDb.select('SELECT title FROM tasks').single['title'],
            'Current task sentinel',
          );
        } finally {
          rollbackDb.close();
        }
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );
}
