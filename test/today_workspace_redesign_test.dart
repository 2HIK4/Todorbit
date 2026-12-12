import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/app_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/domain/appearance.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/features/calendar/event_editor.dart';
import 'package:life_manager/features/shared/app_spacing.dart';
import 'package:life_manager/features/shared/app_task_row.dart';
import 'package:life_manager/features/shared/event_list_group.dart';
import 'package:life_manager/features/shared/today_event_row.dart';
import 'package:life_manager/features/shared/app_theme.dart';
import 'package:life_manager/features/shared/panel_resize_handle.dart';
import 'package:life_manager/features/workspace/task_editor.dart';
import 'package:life_manager/features/workspace/workspace.dart';

void main() {
  late AppDatabase database;
  late AppController controller;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    controller = AppController(LifeRepository(database));
    final now = DateTime.now();
    final start = DateUtils.dateOnly(now);
    await controller.repository.addEvent(
      EventDraft(
        title: 'Calendar commitment',
        startsAt: start,
        endsAt: DateTime(now.year, now.month, now.day + 1),
      ),
    );
    await controller.repository.addTask(
      TaskDraft(
        title: 'Prepare the weekly review',
        scheduledDate: localDate(now),
        deadlineDate: localDate(DateTime(now.year, now.month, now.day + 2)),
      ),
    );
    await controller.refresh();
  });

  tearDown(() => database.close());

  Future<void> open(
    WidgetTester tester,
    Brightness brightness, {
    Size size = const Size(1440, 900),
  }) async {
    const activation = MethodChannel('life_manager/activation');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(activation, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(activation, null));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appControllerProvider.overrideWith((ref) => controller)],
        child: MaterialApp(
          theme: buildAppTheme(
            brightness,
            brightness == Brightness.light
                ? ThemePalette.light
                : ThemePalette.dark,
          ),
          home: const Workspace(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Today opens fixed events and keeps the task list distinct', (
    tester,
  ) async {
    await open(tester, Brightness.light);
    expect(find.text('On your calendar'), findsOneWidget);
    expect(find.text('Planned tasks'), findsOneWidget);
    expect(find.text('Prepare the weekly review'), findsOneWidget);
    await tester.tap(find.text('Calendar commitment'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EventEditor>(find.byType(EventEditor)).event?.title,
      'Calendar commitment',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'desktop workspace views expand to available width at responsive sizes',
    (tester) async {
      await open(tester, Brightness.light);
      await controller.repository.addTask(
        const TaskDraft(title: 'Anytime task'),
      );
      final now = DateTime.now();
      final pastEnd = now.subtract(const Duration(minutes: 1));
      final hasPastEventToday = DateUtils.isSameDay(pastEnd, now);
      if (hasPastEventToday) {
        await controller.repository.addEvent(
          EventDraft(
            title: 'Past commitment',
            startsAt: pastEnd.subtract(const Duration(minutes: 30)),
            endsAt: pastEnd,
          ),
        );
      }
      await controller.refresh();
      await tester.pumpAndSettle();

      final sizes = [
        const Size(800, 600),
        const Size(1440, 900),
        const Size(1920, 1080),
        const Size(3440, 1440),
      ];
      const taskViews = [
        WorkspaceView.today,
        WorkspaceView.all,
        WorkspaceView.anytime,
        WorkspaceView.category,
        WorkspaceView.project,
        WorkspaceView.saved,
      ];

      for (final size in sizes) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        final workspace = tester.getRect(find.byType(Scaffold).first);
        final sidebarEdge = tester
            .getRect(find.byType(VerticalDivider).first)
            .right;
        final expectedRowWidth =
            workspace.right - sidebarEdge - AppLayout.pageInsetH * 2;

        for (final view in taskViews) {
          controller.navigate(
            view,
            id: switch (view) {
              WorkspaceView.category => 'layout-category',
              WorkspaceView.project => 'layout-project',
              WorkspaceView.saved => 'layout-saved-view',
              _ => null,
            },
          );
          await tester.pumpAndSettle();

          final newTask = find.ancestor(
            of: find.text('New task'),
            matching: find.byType(FilledButton),
          );
          expect(newTask, findsOneWidget);
          expect(
            tester.getRect(newTask).right,
            closeTo(workspace.right - AppLayout.pageInsetH, 1),
            reason: '$view at ${size.width} logical pixels',
          );
          if (view == WorkspaceView.today ||
              view == WorkspaceView.all ||
              view == WorkspaceView.anytime) {
            expect(
              tester.getSize(find.byType(AppTaskRow).first).width,
              closeTo(expectedRowWidth, 1),
              reason: '$view task row at ${size.width} logical pixels',
            );
          }
          if (view == WorkspaceView.today) {
            expect(
              tester.getSize(find.byType(TodayEventRow).first).width,
              closeTo(expectedRowWidth, 1),
            );
            if (hasPastEventToday) {
              expect(
                tester.getSize(find.byType(PastEventsHeading)).width,
                closeTo(expectedRowWidth, 1),
              );
            }
          }
        }

        controller.navigate(WorkspaceView.calendar);
        await tester.pumpAndSettle();
        final addEvent = find.ancestor(
          of: find.text('Event'),
          matching: find.byType(FilledButton),
        );
        expect(addEvent, findsOneWidget);
        expect(
          tester.getRect(addEvent).right,
          closeTo(workspace.right - AppLayout.pageInsetH, 1),
          reason: 'Calendar at ${size.width} logical pixels',
        );
      }

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'task details panel narrows the list and closing restores the workspace',
    (tester) async {
      await open(tester, Brightness.light);
      final row = find.byType(AppTaskRow).first;
      final fullWidth = tester.getSize(row).width;
      expect(fullWidth, greaterThan(900));

      await tester.tap(find.text('Prepare the weekly review'));
      await tester.pumpAndSettle();
      final panel = find.byKey(const ValueKey('desktop-task-editor-panel'));
      expect(panel, findsOneWidget);
      final panelWidth = tester.getSize(panel).width;
      expect(panelWidth, closeTo(AppLayout.panelWideWidth, 1));
      expect(
        tester.getSize(find.byType(AppTaskRow).first).width,
        lessThan(fullWidth),
      );

      await tester.tap(find.byTooltip('Close details'));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(
        tester.getSize(find.byType(AppTaskRow).first).width,
        closeTo(fullWidth, 1),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('resize keeps the edit draft when the workspace becomes narrow', (
    tester,
  ) async {
    await open(tester, Brightness.dark);
    await tester.tap(find.text('Prepare the weekly review'));
    await tester.pumpAndSettle();
    final editor = find.byType(TaskEditor);
    final title = find.byKey(const ValueKey('task-title-field'));
    final handle = find.byType(PanelResizeHandle);
    expect(handle, findsOneWidget);
    await tester.enterText(title, 'Unsaved weekly review');
    final before = tester.getSize(editor).width;
    await tester.drag(handle, const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(editor).width, greaterThan(before));
    expect(controller.taskPanelWidth, greaterThan(before));

    tester.view.physicalSize = const Size(800, 660);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(handle, findsNothing);
    expect(find.text('Todorbit'), findsNothing);
    expect(tester.getSize(editor).width, greaterThan(600));
    expect(
      tester.widget<TextField>(title).controller?.text,
      'Unsaved weekly review',
    );
    expect(tester.widget<TextField>(title).maxLines, greaterThan(1));
    expect(find.text('Save changes').hitTestable(), findsOneWidget);

    await tester.tap(find.byTooltip('Close details'));
    await tester.pumpAndSettle();
    expect(find.text('Discard unsaved changes?'), findsOneWidget);
    expect(controller.tasks.single.title, 'Prepare the weekly review');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !Platform.isWindows);
}
