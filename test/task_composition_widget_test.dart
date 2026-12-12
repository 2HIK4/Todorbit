import 'test_privacy.dart';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/app_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/main.dart';
import 'package:life_manager/features/workspace/checklist_groups_section.dart';
import 'package:life_manager/features/workspace/task_editor.dart';
import 'package:life_manager/features/workspace/task_details_view.dart';

void main() {
  testWidgets('draft subtask dialog closes without a disposed spelling field', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    final database = AppDatabase(NativeDatabase.memory());
    final controller = AppController(LifeRepository(database));
    await controller.refresh();
    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => controller)],
          child: const MaterialApp(
            home: Scaffold(
              body: SizedBox(width: 500, height: 1100, child: TaskEditor()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Checklist and subtasks'));
      await tester.tap(find.text('Checklist and subtasks'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Add subtask'));
      await tester.tap(find.text('Add subtask'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Title').last,
        'Research and write the project summary',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text('Research and write the project summary'),
        findsOneWidget,
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await database.close();
      await tester.binding.setSurfaceSize(null);
    }
  });

  testWidgets(
    'saved checklist removes immediately, preserves text undo and restores in order',
    (tester) async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final repo = LifeRepository(database);
      final task = await repo.addTask(const TaskDraft(title: 'Packing'));
      for (final title in ['Map', 'Water', 'Food']) {
        await repo.addChecklistItem(task.id, title);
      }
      final initial = await repo.checklistItems();
      await repo.updateChecklistItem(initial[1], done: true);
      final controller = AppController(repo);
      await controller.refresh();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => controller)],
          child: MaterialApp(
            theme: ThemeData(platform: TargetPlatform.windows),
            home: Scaffold(
              body: SingleChildScrollView(
                child: ChecklistGroupsSection(taskId: task.id),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> remove(String title) async {
        await tester.tap(find.byTooltip('Checklist actions for $title'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove'));
        await tester.pumpAndSettle();
        expect(find.text('Remove item?'), findsNothing);
      }

      Future<void> ctrlZ() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
      }

      await remove('Water');
      expect(find.text('Water'), findsNothing);
      await remove('Map');
      expect((await repo.checklistItems()).map((i) => i.title), ['Food']);
      expect(find.textContaining('Ctrl+Z'), findsOneWidget);

      final field = find.byType(TextField);
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.enterText(field, 'Draft');
      await tester.pump(const Duration(milliseconds: 600));
      await ctrlZ();
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect((await repo.checklistItems()).map((i) => i.title), ['Food']);

      tester
          .widget<EditableText>(find.byType(EditableText))
          .focusNode
          .unfocus();
      await tester.pump();
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect((await repo.checklistItems()).map((i) => i.title), [
        'Map',
        'Food',
      ]);
      await ctrlZ();
      final restored = await repo.checklistItems();
      expect(restored.map((i) => i.id), initial.map((i) => i.id));
      expect(restored.map((i) => i.position), initial.map((i) => i.position));
      expect(restored[1].done, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'legacy and named checklists collapse independently and can move',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final repo = LifeRepository(database);
      final task = await repo.addTask(const TaskDraft(title: 'Packing'));
      await repo.addChecklistItem(task.id, 'Map');
      final group = await repo.addChecklistGroup(task.id, 'Supplies');
      await repo.addChecklistItem(task.id, 'Water', groupId: group.id);
      await repo.addChecklistItem(task.id, 'Food', groupId: group.id);
      final controller = AppController(repo);
      await controller.refresh();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => controller)],
          child: MaterialApp(
            theme: ThemeData.dark().copyWith(platform: TargetPlatform.android),
            home: Scaffold(
              body: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(1.5)),
                  child: SingleChildScrollView(
                    child: ChecklistGroupsSection(taskId: task.id),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Checklist')).dy,
        lessThan(tester.getTopLeft(find.text('Supplies')).dy),
      );
      await tester.tap(find.text('Checklist'));
      await tester.pumpAndSettle();
      expect(find.text('Map'), findsNothing);
      expect(find.text('Water'), findsOneWidget);

      final items = await repo.checklistItems();
      final water = items.firstWhere((i) => i.title == 'Water');
      final food = items.firstWhere((i) => i.title == 'Food');
      final row = find.byKey(ValueKey(water.id));
      final dragHandle = find.descendant(
        of: row,
        matching: find.byTooltip('Drag to reorder'),
      );
      final gesture = await tester.startGesture(tester.getCenter(dragHandle));
      await gesture.moveBy(const Offset(0, 25));
      await tester.pump();
      await gesture.moveTo(
        tester.getBottomRight(find.byKey(ValueKey(food.id))) -
            const Offset(15, -40),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        (await repo.checklistItems())
            .where((i) => i.groupId == group.id)
            .map((i) => i.title),
        ['Food', 'Water'],
      );

      await tester.tap(find.byTooltip('Checklist actions: Supplies'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move up'));
      await tester.pumpAndSettle();
      expect((await repo.checklistGroups()).map((g) => g.title), [
        'Supplies',
        'Checklist',
      ]);
      final map = (await repo.checklistItems()).singleWhere(
        (i) => i.title == 'Map',
      );
      expect(map.id, items.singleWhere((i) => i.title == 'Map').id);
      expect(map.groupId, (await repo.checklistGroups()).last.id);
      expect(find.text('Map'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('task details add a checklist item and a real subtask', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    final database = AppDatabase(NativeDatabase.memory());
    final repository = LifeRepository(database);
    final parent = await repository.addTask(const TaskDraft(title: 'Course'));
    final controller = AppController(repository);
    controller.taskViewPreferences = controller.taskViewPreferences.copyWith(
      detailPresentation: 'fullPage',
    );
    await controller.refresh();
    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appControllerProvider.overrideWith((ref) => controller),
            privacyOverride,
          ],
          child: const LifeManagerApp(),
        ),
      );
      await tester.tap(find.widgetWithText(ListTile, 'All tasks'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Course'));
      await tester.pumpAndSettle();
      expect(find.text('Task Details'), findsOneWidget);
      final checklist = find.byKey(const ValueKey('saved-checklist-entry'));
      final editorScroll = find
          .descendant(
            of: find.byType(TaskDetailsView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(checklist, 180, scrollable: editorScroll);
      await tester.tap(checklist);
      await tester.pumpAndSettle();
      final editable = find.descendant(
        of: checklist,
        matching: find.byType(EditableText),
      );
      const titles = ['Watch lesson 1', 'Take notes', 'Review examples'];
      for (final title in titles) {
        expect(
          tester.widget<EditableText>(editable).focusNode.hasFocus,
          isTrue,
        );
        tester.testTextInput.enterText(title);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
      }
      expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        (await repository.checklistItems()).map((item) => item.title),
        titles,
      );
      final addSubtask = find.text('Add subtask');
      await tester.scrollUntilVisible(
        addSubtask,
        180,
        scrollable: editorScroll,
      );
      await tester.tap(addSubtask);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Title *').last,
        'Build project',
      );
      await tester.tap(find.text('Create task'));
      await tester.pumpAndSettle();
      final children = await repository.taskParents();
      expect(children.values, contains(parent.id));
      expect((await repository.tasks()), hasLength(2));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await database.close();
      await tester.binding.setSurfaceSize(null);
    }
  });
}
