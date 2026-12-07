import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/smart_import/smart_import_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/backup_service.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/domain/smart_import/import_document.dart';
import 'package:life_manager/domain/smart_import/import_plan.dart';
import 'package:life_manager/domain/smart_import/todorbit_v1.dart';
import 'package:life_manager/features/shared/event_list_group.dart';
import 'package:path/path.dart' as path;

ImportDocument _decodeMap(Map<String, Object?> data) =>
    decodeTodorbit(Uint8List.fromList(utf8.encode(jsonEncode(data))));

void main() {
  test('v2 example file decodes and forms a valid apply plan', () async {
    final file = File('docs/import-protocol/examples/v2-features.todorbit');
    final doc = await const TodorbitV1Adapter().read(file.openRead());
    expect(doc.protocolVersion, 2);
    final plan = ImportValidator.plan(ImportContent(doc));
    expect(plan.canApply, isTrue);
  });

  test('v1 remains capped at 250 items and rejects v2-only fields', () {
    final overLimit = {
      'format': todorbitImportFormat,
      'version': 1,
      'title': 'Too big for v1',
      'tasks': [
        for (var i = 0; i < 251; i++) {'id': 't-$i', 'title': 'Task $i'},
      ],
    };
    expect(
      () => _decodeMap(overLimit),
      throwsA(
        isA<TodorbitFileException>().having(
          (e) => e.problem,
          'problem',
          TodorbitFileProblem.limit,
        ),
      ),
    );

    final v2FieldInV1 = {
      'format': todorbitImportFormat,
      'version': 1,
      'title': 'Invalid v1 field',
      'tasks': [
        {
          'id': 't-1',
          'title': 'Task 1',
          'resources': [
            {'title': 'Doc', 'url': 'https://example.com'},
          ],
        },
      ],
    };
    expect(
      () => _decodeMap(v2FieldInV1),
      throwsA(
        isA<TodorbitFileException>().having(
          (e) => e.problem,
          'problem',
          TodorbitFileProblem.unsupportedField,
        ),
      ),
    );
  });

  test('v2 rejects unsafe resource URLs (file/javascript/data)', () {
    for (final badUrl in [
      'file:///C:/secret.txt',
      'javascript:alert(1)',
      'data:text/plain,hi',
    ]) {
      final doc = _decodeMap({
        'format': todorbitImportFormat,
        'version': 2,
        'title': 'Bad URL',
        'tasks': [
          {
            'id': 't-1',
            'title': 'Unsafe link',
            'resources': [
              {'title': 'Bad', 'url': badUrl},
            ],
          },
        ],
      });
      final plan = ImportValidator.plan(ImportContent(doc));
      expect(plan.canApply, isFalse, reason: badUrl);
    }
  });

  test('v2 handles >250 subtasks, property parity, history, selective rollback, and file recovery', () async {
    final dir = await Directory.systemTemp.createTemp('todorbit_v2_test_');
    final dbFile = File(path.join(dir.path, 'todorbit.db'));
    final db = await AppDatabase.open(dbFile);
    final repo = LifeRepository(db);
    final backup = BackupService(dbFile);
    final controller = SmartImportController(
      repository: repo,
      backup: backup,
      refreshAfterCommit: () async {},
    );
    try {
      // Seed an unrelated task with a matching title to verify protection.
      final unrelated = await repo.addTask(
        const TaskDraft(title: 'Unrelated Same Title', notes: 'Personal note'),
      );

      // 1. Large v2 plan with 260 subtasks + 1 parent + recurrence + resources + allDay event
      final largeDoc = _decodeMap({
        'format': todorbitImportFormat,
        'version': 2,
        'title': 'Large v2 Course',
        'categories': [
          {'id': 'cat-1', 'title': 'Engineering', 'icon': 'code'},
        ],
        'projects': [
          {
            'id': 'proj-1',
            'title': 'Compilers',
            'categoryId': 'cat-1',
            'icon': 'memory',
          },
        ],
        'tasks': [
          {
            'id': 'parent-1',
            'title': 'Compiler Modules',
            'projectId': 'proj-1',
            'scheduledDay': '2099-04-01',
            'recurrence': {
              'kind': 'weekly',
              'interval': 1,
              'maxOccurrences': 4,
            },
            'resources': [
              {'title': 'Lectures', 'url': 'https://example.com/lectures'},
              {'title': 'Repo', 'url': 'https://example.com/repo'},
            ],
          },
          {
            'id': 'task-extra',
            'title': 'Unrelated Same Title',
            'notes': 'Imported note',
            'scheduledDay': '2099-04-02',
            'projectId': 'proj-1',
          },
          for (var i = 0; i < 260; i++)
            {
              'id': 'sub-$i',
              'title': 'Module $i',
              'parentId': 'parent-1',
              'projectId': 'proj-1',
              if (i == 0)
                'resources': [
                  {'title': 'Subtask Doc', 'url': 'https://example.com/sub0'},
                ],
            },
        ],
        'events': [
          {
            'id': 'evt-allday',
            'title': 'Exam Day',
            'allDay': true,
            'startsAt': '2099-05-01',
            'endsAt': '2099-05-02',
            'projectId': 'proj-1',
            'color': '#1E88E5',
            'icon': 'event',
            'reminderMinutes': 30,
          },
        ],
      });

      final view = await controller.create(largeDoc);
      final conf = await controller.review(view.draft!.revision);
      expect(conf.plan.canApply, isTrue);
      final applyRes = await controller.confirm(conf);
      expect(applyRes.replayed, isFalse);

      // Verify all 262 imported tasks + 1 unrelated task exist.
      final allTasks = await repo.tasks();
      expect(allTasks.length, 263);

      // Verify resources on parent and subtask.
      final parentDbId = applyRes.receipt.created['parent-1']!.id;
      final sub0DbId = applyRes.receipt.created['sub-0']!.id;
      final parentResources = await repo.taskResources(parentDbId);
      final sub0Resources = await repo.taskResources(sub0DbId);
      expect(parentResources, hasLength(2));
      expect(sub0Resources, hasLength(1));
      expect(sub0Resources.single.label, 'Subtask Doc');

      // Verify category icon & all-day event.
      final icons = await repo.entityIcons();
      expect(
        icons['category:${applyRes.receipt.created['cat-1']!.id}'],
        'code',
      );
      final events = await repo.events();
      expect(events.single.allDay, isTrue);
      expect(events.single.colorValue, 0xFF1E88E5);

      // Verify duplicate detection on re-open.
      final dupPlan = await repo.reviewImport(ImportContent(largeDoc));
      expect(
        dupPlan.diagnostics.any((d) => d.code == 'duplicate.exact_document'),
        isTrue,
      );

      // 2. Import History & Selective Rollback protection
      final history = await controller.listHistory();
      expect(history, hasLength(1));
      expect(history.single.title, 'Large v2 Course');
      expect(history.single.protocolVersion, 2);

      // Modify sub-1 and complete sub-2 -> both must be protected by default.
      final sub1 = (await repo.tasks()).firstWhere(
        (t) => t.title == 'Module 1',
      );
      final sub2 = (await repo.tasks()).firstWhere(
        (t) => t.title == 'Module 2',
      );
      await repo.updateTask(sub1, const TaskDraft(title: 'Module 1 (edited)'));
      await repo.updateTask(
        sub2,
        TaskDraft(title: sub2.title, status: TaskStatus.completed),
      );

      final rbPreview = await controller.previewRollback(
        applyRes.receipt.draftId,
      );
      expect(
        rbPreview.items.firstWhere((i) => i.localId == 'sub-1').state,
        ImportRollbackState.modified,
      );
      expect(
        rbPreview.items.firstWhere((i) => i.localId == 'sub-2').state,
        ImportRollbackState.completed,
      );

      // Default rollback removes exact matches but protects sub-1, sub-2, and unrelated.
      final rbRes = await controller.commitRollback(
        rbPreview,
        selectedLocalIds: {'sub-0', 'sub-1', 'sub-2'},
      );
      expect(rbRes.removedCount, 1);
      expect(rbRes.protectedSkippedCount, 2);
      final remainingTitles = (await repo.tasks()).map((t) => t.title).toSet();
      expect(remainingTitles, contains('Unrelated Same Title'));
      expect(remainingTitles, contains('Module 1 (edited)'));
      expect(remainingTitles, contains('Module 2'));
      expect(remainingTitles, isNot(contains('Module 0')));

      // 3. Remove Previous Import using file without receipt
      await db.customUpdate(
        'DELETE FROM smart_import_receipts WHERE draft_id=?',
        variables: [Variable.withString(applyRes.receipt.draftId)],
      );
      final filePreview = await controller.previewRemoveByFile(largeDoc);
      final extraMatch = filePreview.items.firstWhere(
        (i) => i.localId == 'task-extra',
      );
      expect(extraMatch.state, ImportRollbackState.exactMatch);
      expect(extraMatch.dbId, isNot(unrelated.id));

      final fileRb = await controller.commitRollback(
        filePreview,
        selectedLocalIds: {'task-extra'},
      );
      expect(fileRb.removedCount, 1);
      // Unrelated task with same title must still exist!
      final stillExists = (await repo.tasks()).any((t) => t.id == unrelated.id);
      expect(stillExists, isTrue);
    } finally {
      await controller.dispose();
      await db.close();
      await dir.delete(recursive: true);
    }
  });

  testWidgets(
    'EventListGroupView exposes Edit series and Move entire series to Trash',
    (tester) async {
      FixedEvent? edited;
      FixedEvent? trashed;
      final event = FixedEvent(
        id: 'evt-1',
        title: 'Standup',
        notes: '',
        startsAt: DateTime.utc(2099, 3, 17, 9),
        endsAt: DateTime.utc(2099, 3, 17, 9, 30),
        repeat: const EventRepeat(kind: EventRepeatKind.daily, interval: 1),
        seriesFamilyId: 'fam-1',
        createdAt: DateTime.utc(2099, 1, 1),
        updatedAt: DateTime.utc(2099, 1, 1),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EventListGroupView(
              group: EventListGroup('series:fam-1', [event], recurring: true),
              onEditSeries: (e) => edited = e,
              onTrashSeries: (e) => trashed = e,
              row: (e) => ListTile(title: Text(e.title)),
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Series options'));
      await tester.pumpAndSettle();
      expect(find.text('Edit series'), findsOneWidget);
      expect(find.text('Move entire series to Trash'), findsOneWidget);
      await tester.tap(find.text('Edit series'));
      await tester.pumpAndSettle();
      expect(edited?.id, 'evt-1');

      await tester.tap(find.byTooltip('Series options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move entire series to Trash'));
      await tester.pumpAndSettle();
      expect(trashed?.id, 'evt-1');
    },
  );

  test('reimporting an updated plan auto-reuses destinations and adds new items only', () async {
    final dir = await Directory.systemTemp.createTemp('si_reimport_test_');
    final dbFile = File(path.join(dir.path, 'todorbit.db'));
    final db = await AppDatabase.open(dbFile);
    final repo = LifeRepository(db);
    final backup = BackupService(dbFile);
    final controller = SmartImportController(
      repository: repo,
      backup: backup,
      refreshAfterCommit: () async {},
    );
    try {
      final initialDoc = _decodeMap({
        'format': todorbitImportFormat,
        'version': 2,
        'title': 'Weekly Plan v1',
        'categories': [
          {'id': 'cat-w', 'title': 'SI2 Weekly'},
        ],
        'projects': [
          {'id': 'proj-w', 'title': 'SI2 Sprint', 'categoryId': 'cat-w'},
        ],
        'tasks': [
          {'id': 't-1', 'title': 'Existing Task 1', 'projectId': 'proj-w'},
          {'id': 't-2', 'title': 'Existing Task 2', 'projectId': 'proj-w'},
        ],
      });
      final v1 = await controller.create(initialDoc);
      final c1 = await controller.review(v1.draft!.revision);
      await controller.confirm(c1);

      // Modify t-1 and complete t-2 in live planner.
      final liveTasks = await repo.tasks();
      final t1 = liveTasks.firstWhere((t) => t.title == 'Existing Task 1');
      final t2 = liveTasks.firstWhere((t) => t.title == 'Existing Task 2');
      await repo.updateTask(
        t1,
        const TaskDraft(title: 'Existing Task 1 (edited)'),
      );
      await repo.updateTask(
        t2,
        TaskDraft(title: t2.title, status: TaskStatus.completed),
      );

      final updatedDoc = _decodeMap({
        'format': todorbitImportFormat,
        'version': 2,
        'title': 'Weekly Plan v2',
        'categories': [
          {'id': 'cat-w', 'title': 'SI2 Weekly'},
        ],
        'projects': [
          {'id': 'proj-w', 'title': 'SI2 Sprint', 'categoryId': 'cat-w'},
        ],
        'tasks': [
          {'id': 't-1', 'title': 'Existing Task 1', 'projectId': 'proj-w'},
          {'id': 't-2', 'title': 'Existing Task 2', 'projectId': 'proj-w'},
          {'id': 't-3', 'title': 'Brand New Task 3', 'projectId': 'proj-w'},
          {'id': 't-4', 'title': 'Brand New Task 4', 'projectId': 'proj-w'},
        ],
      });
      final v2 = await controller.create(updatedDoc);
      final c2 = await controller.review(v2.draft!.revision);
      expect(c2.plan.canApply, isTrue);
      expect(c2.plan.mappedDestinations, 2);
      expect(c2.plan.skipped, 2);
      final res2 = await controller.confirm(c2);
      expect(res2.receipt.created.length, 2);

      final after = await repo.tasks();
      expect(after.length, 4);
      expect(after.any((t) => t.title == 'Existing Task 1 (edited)'), isTrue);
      expect(
        after.firstWhere((t) => t.id == t2.id).status,
        TaskStatus.completed,
      );
      expect(after.any((t) => t.title == 'Brand New Task 3'), isTrue);
      expect(after.any((t) => t.title == 'Brand New Task 4'), isTrue);
    } finally {
      await controller.dispose();
      await db.close();
      await dir.delete(recursive: true);
    }
  });
}
