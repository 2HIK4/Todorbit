import 'support/editor_disclosure.dart';

import 'package:life_manager/features/shared/anchored_select_field.dart';
import 'package:life_manager/features/shared/app_modal_shell.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/app_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/features/shared/icon_picker.dart';
import 'package:life_manager/features/workspace/task_editor.dart';

void main() {
  test('all registered icon choices have unique keys and known fallbacks', () {
    expect(builtInIcons.length, greaterThan(20));
    for (final entry in builtInIcons.entries) {
      expect(entry.value.fontFamily, 'MaterialIcons', reason: entry.key);
      expect(entry.value.codePoint, greaterThan(0), reason: entry.key);
      expect(iconForKey(entry.key, Icons.error), entry.value);
    }
    expect(
      iconForKey('retired-icon', Icons.task_alt_outlined),
      Icons.task_alt_outlined,
    );
  });

  testWidgets(
    'icon picker keeps its panel size while filtering and returns a choice',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      var chosen = false;
      String? selected = 'task';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    final result = await chooseBuiltInIcon(
                      context,
                      current: 'task',
                    );
                    chosen = result.$1;
                    selected = result.$2;
                  },
                  child: const Text('Pick icon'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick icon'));
      await tester.pumpAndSettle();
      expect(find.text('Choose icon'), findsOneWidget);
      final dialog = find.byType(Dialog);
      final initialSize = tester.getSize(dialog);
      final search = find.byType(TextField);
      expect(tester.widget<TextField>(search).autofocus, isTrue);

      await tester.enterText(search, 'zzz');
      await tester.pumpAndSettle();
      expect(find.textContaining('No icons match'), findsOneWidget);
      expect(tester.getSize(dialog), initialSize);

      await tester.enterText(search, 'code');
      await tester.pumpAndSettle();
      expect(find.widgetWithIcon(IconButton, Icons.code), findsOneWidget);
      expect(tester.getSize(dialog), initialSize);

      await tester.enterText(search, '');
      await tester.pumpAndSettle();
      expect(tester.getSize(dialog), initialSize);
      expect(find.byType(AppModalShell), findsOneWidget);

      await tester.tap(find.widgetWithIcon(IconButton, Icons.code));
      await tester.pumpAndSettle();
      expect(chosen, isTrue);
      expect(selected, 'code');
      expect(find.text('Choose icon'), findsNothing);
    },
  );

  testWidgets('icon grid centers rows and keeps symmetric side spacing', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => chooseBuiltInIcon(context, current: null),
                child: const Text('Pick icon'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Pick icon'));
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    final initialSize = tester.getSize(dialog);
    final grid = find.descendant(
      of: dialog,
      matching: find.byType(SingleChildScrollView),
    );
    final icons = find.descendant(of: grid, matching: find.byType(IconButton));
    List<Rect> iconRects() => icons
        .evaluate()
        .map(
          (element) =>
              tester.getRect(find.byElementPredicate((e) => e == element)),
        )
        .toList();

    final gridRect = tester.getRect(grid);
    final all = iconRects();
    expect(all, isNotEmpty);
    for (final rect in all) {
      expect(rect.size, const Size(52, 52));
    }
    final top = all.map((rect) => rect.top).reduce((a, b) => a < b ? a : b);
    final firstRow = all.where((rect) => (rect.top - top).abs() < 0.5).toList();
    final firstLeft = firstRow
        .map((rect) => rect.left)
        .reduce((a, b) => a < b ? a : b);
    final firstRight = firstRow
        .map((rect) => rect.right)
        .reduce((a, b) => a > b ? a : b);
    expect(
      firstLeft - gridRect.left,
      closeTo(gridRect.right - firstRight, 0.5),
    );

    final search = find.byType(TextField);
    await tester.enterText(search, 'code');
    await tester.pumpAndSettle();
    final single = iconRects().single;
    expect(single.center.dx, closeTo(gridRect.center.dx, 0.5));
    expect(tester.getSize(dialog), initialSize);

    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    expect(tester.getSize(dialog), initialSize);
    expect(tester.takeException(), isNull);
  });

  testWidgets('icon picker fits a compact window with large text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 800);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => chooseBuiltInIcon(context, current: null),
                child: const Text('Pick icon'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Pick icon'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byType(Dialog));
    expect(rect.width, lessThanOrEqualTo(320));
    expect(rect.height, lessThanOrEqualTo(800));
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('No icons match'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('icon picker scrolls its grid inside a short panel', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 340);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => chooseBuiltInIcon(context, current: null),
                child: const Text('Pick icon'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Pick icon'));
    await tester.pumpAndSettle();
    final grid = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(SingleChildScrollView),
    );
    expect(grid, findsOneWidget);
    final searchPosition = tester.getTopLeft(find.byType(TextField));
    final cancelPosition = tester.getTopLeft(find.text('Cancel'));
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: grid, matching: find.byType(Scrollable)),
        )
        .position;
    expect(position.maxScrollExtent, greaterThan(0));
    await tester.drag(grid, const Offset(0, -140));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    expect(tester.getTopLeft(find.byType(TextField)), searchPosition);
    expect(tester.getTopLeft(find.text('Cancel')), cancelPosition);
    expect(tester.getSize(find.byType(Dialog)).height, lessThanOrEqualTo(340));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'task editor keeps unsaved fields while creating category and project',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 850));
      final db = AppDatabase(NativeDatabase.memory());
      final controller = AppController(LifeRepository(db));
      await controller.refresh();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appControllerProvider.overrideWith((ref) => controller),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: Center(
                  child: SizedBox(width: 500, height: 760, child: TaskEditor()),
                ),
              ),
            ),
          ),
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Title *'),
          'Keep this title',
        );
        await expandEditorSection(tester, 'Notes');
        await tester.enterText(
          find.widgetWithText(TextField, 'Notes'),
          'Draft notes',
        );
        await expandEditorSection(tester, 'Organization');
        await tester.ensureVisible(
          find.widgetWithText(AnchoredSelectField<String?>, 'Category'),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(AnchoredSelectField<String?>, 'Category'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('+ New Category').last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'category name'),
          'Study',
        );
        await tester.tap(find.text('Create').last);
        await tester.pumpAndSettle();
        expect(controller.categories.single.name, 'Study');
        await tester.drag(find.byType(ListView).first, const Offset(0, 1000));
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.widgetWithText(TextField, 'Title *')).dy,
          greaterThan(tester.getBottomLeft(find.text('New task')).dy),
        );
        expect(
          tester
              .widget<TextField>(find.widgetWithText(TextField, 'Title *'))
              .controller!
              .text,
          'Keep this title',
        );
        expect(
          tester
              .widget<TextField>(find.widgetWithText(TextField, 'Notes'))
              .controller!
              .text,
          'Draft notes',
        );
        await tester.ensureVisible(
          find.widgetWithText(AnchoredSelectField<String?>, 'Project'),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(AnchoredSelectField<String?>, 'Project'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('+ New Project').last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'project name'),
          'Flutter',
        );
        await tester.tap(find.text('Create').last);
        await tester.pumpAndSettle();
        expect(controller.projects.single.name, 'Flutter');
        await tester.tap(find.text('Create task'));
        await tester.pumpAndSettle();
        expect(controller.tasks.single.title, 'Keep this title');
        expect(controller.tasks.single.notes, 'Draft notes');
        expect(
          controller.tasks.single.categoryId,
          controller.categories.single.id,
        );
        expect(
          controller.tasks.single.projectId,
          controller.projects.single.id,
        );
        expect(
          controller.tasks.single.scheduledDate,
          localDate(DateTime.now()),
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await db.close();
        await tester.binding.setSurfaceSize(null);
      }
    },
  );

  testWidgets('existing task title stays below header in narrow editor', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 560));
    final db = AppDatabase(NativeDatabase.memory());
    final repo = LifeRepository(db);
    final task = await repo.addTask(const TaskDraft(title: 'Existing task'));
    final controller = AppController(repo);
    await controller.refresh();
    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => controller)],
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 520,
                child: TaskEditor(task: task),
              ),
            ),
          ),
        ),
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -900));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, 1500));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.widgetWithText(TextField, 'Title *')).dy,
        greaterThan(tester.getBottomLeft(find.text('Task details')).dy),
      );
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await db.close();
      await tester.binding.setSurfaceSize(null);
    }
  });
}
