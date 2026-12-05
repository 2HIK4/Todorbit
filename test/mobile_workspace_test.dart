import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:life_manager/features/shared/app_theme.dart';
import 'package:life_manager/features/shared/app_theme_tokens.dart';
import 'package:life_manager/domain/appearance.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/app_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/data/mobile_preference_store.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/domain/recurrence.dart';
import 'package:life_manager/features/workspace/series_editor.dart';
import 'package:life_manager/features/mobile/mobile_workspace.dart';
import 'package:life_manager/features/calendar/event_editor.dart';
import 'package:life_manager/platform/android/android_surfaces.dart';
import 'package:life_manager/features/mobile/mobile_settings.dart';
import 'package:life_manager/features/workspace/task_editor.dart';
import 'package:life_manager/features/settings/theme_dialog.dart';
import 'package:life_manager/features/settings/task_view_settings_dialog.dart';
import 'package:life_manager/features/templates/templates_dialog.dart';
import 'package:life_manager/features/search/advanced_search_dialog.dart';

void main() {
  late Directory root;
  late AppDatabase database;
  late AppController controller;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('todorbit-mobile-test-');
    database = AppDatabase(NativeDatabase.memory());
    controller = AppController(LifeRepository(database));
    await controller.refresh();
  });
  tearDown(() async {
    await database.close();
    await root.delete(recursive: true);
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double scale = 1,
    bool rtl = false,
    bool dark = false,
    String? link,
    bool locked = false,
  }) async {
    await tester.binding.setSurfaceSize(size);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appControllerProvider.overrideWith((ref) => controller)],
        child: MaterialApp(
          theme: buildAppTheme(
            dark ? Brightness.dark : Brightness.light,
            dark ? ThemePalette.dark : ThemePalette.light,
            android: true,
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: Directionality(
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: child!,
            ),
          ),
          home: MobileWorkspace(
            initialLink: link,
            locked: locked,
            preferenceStore: MobilePreferenceStore(
              File('${root.path}/mobile.json'),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('groups only matching tasks and events in a compact Category', (
    tester,
  ) async {
    final repo = controller.repository;
    final category = await repo.addCategory('Practice');
    final start = DateTime.now().add(const Duration(days: 2));
    final day = localDate(DateTime.now());
    await repo.addRecurringTask(
      TaskDraft(
        title: 'Daily practice',
        scheduledDate: day,
        categoryId: category.id,
      ),
      RecurrenceRule(
        kind: RecurrenceKind.daily,
        startDate: day,
        maxOccurrences: 3,
      ),
    );
    await controller.refresh();
    final moved = controller.tasks
        .where((task) => task.title == 'Daily practice')
        .last;
    await repo.updateTask(
      moved,
      TaskDraft(
        title: 'Practice outside category',
        scheduledDate: moved.scheduledDate,
      ),
    );
    await repo.addEvent(
      EventDraft(
        title: 'Seminar series',
        startsAt: start,
        endsAt: start.add(const Duration(hours: 1)),
        categoryId: category.id,
        repeat: EventRepeat(
          kind: EventRepeatKind.daily,
          untilDate: localDate(start.add(const Duration(days: 1))),
        ),
      ),
    );
    await controller.refresh();
    try {
      await open(tester, size: const Size(320, 640), scale: 1.5, dark: true);
      controller.navigate(WorkspaceView.category, id: category.id);
      await tester.pumpAndSettle();
      final eventGroup = find.widgetWithText(ExpansionTile, 'Seminar series');
      expect(eventGroup, findsOneWidget);
      expect(
        find.descendant(
          of: eventGroup,
          matching: find.textContaining('2 occurrences'),
        ),
        findsOneWidget,
      );
      final taskGroup = find.widgetWithText(ExpansionTile, 'Daily practice');
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(taskGroup, 140, scrollable: list);
      expect(
        find.descendant(
          of: taskGroup,
          matching: find.textContaining('2 occurrences'),
        ),
        findsOneWidget,
      );
      expect(find.text('Practice outside category'), findsNothing);
      final actions = find.byTooltip('Recurring series actions');
      expect(
        tester.getSize(actions).width,
        greaterThanOrEqualTo(kMinInteractiveDimension),
      );
      await tester.ensureVisible(actions);
      await tester.pumpAndSettle();
      await tester.tap(actions);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit series'));
      await tester.pumpAndSettle();
      expect(find.byType(SeriesEditorDialog), findsOneWidget);
      expect(find.byType(TaskEditor), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.binding.setSurfaceSize(null);
    }
  });

  testWidgets(
    'mobile search fits large text and keeps an event reachable above the IME',
    (tester) async {
      final start = DateTime.now().add(const Duration(days: 1));
      await controller.repository.addEvent(
        EventDraft(
          title: 'Planning briefing',
          startsAt: start,
          endsAt: start.add(const Duration(hours: 1)),
        ),
      );
      await controller.refresh();
      const size = Size(320, 640);
      const keyboardHeight = 260.0;
      addTearDown(tester.view.resetViewInsets);
      try {
        await open(tester, size: size, scale: 2, dark: true);
        await tester.tap(find.byTooltip('Search tasks and events'));
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: keyboardHeight);
        await tester.enterText(find.byType(TextField), 'briefing');
        await tester.pumpAndSettle();

        final editable = tester
            .state<EditableTextState>(find.byType(EditableText))
            .renderEditable;
        expect(
          editable.size.height,
          greaterThanOrEqualTo(editable.preferredLineHeight),
        );
        for (final label in [
          'Clear search text',
          'Advanced search & filters',
          'Close search',
        ]) {
          final control = tester.getSize(find.byTooltip(label));
          expect(control.width, greaterThanOrEqualTo(kMinInteractiveDimension));
          expect(
            control.height,
            greaterThanOrEqualTo(kMinInteractiveDimension),
          );
        }
        final result = find.text('Planning briefing');
        await tester.scrollUntilVisible(
          result,
          120,
          scrollable: find
              .descendant(
                of: find.byType(RefreshIndicator),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(
          tester.getRect(result).bottom,
          lessThan(size.height - keyboardHeight),
        );
        await tester.tap(result);
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(find.byType(EventEditor), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.binding.setSurfaceSize(null);
      }
    },
  );

  testWidgets(
    'project event edit keeps the project destination and assignment',
    (tester) async {
      final category = await controller.repository.addCategory('University');
      final project = await controller.repository.addProject(
        category.id,
        'Thesis',
      );
      await controller.repository.addEvent(
        EventDraft(
          title: 'Project lecture',
          startsAt: DateTime.now(),
          endsAt: DateTime.now().add(const Duration(hours: 1)),
          categoryId: category.id,
          projectId: project.id,
        ),
      );
      final pastStart = DateTime.now().subtract(const Duration(days: 2));
      await controller.repository.addEvent(
        EventDraft(
          title: 'Earlier lecture',
          startsAt: pastStart,
          endsAt: pastStart.add(const Duration(hours: 1)),
          categoryId: category.id,
          projectId: project.id,
        ),
      );
      await controller.refresh();
      try {
        await open(tester);
        controller.navigate(WorkspaceView.project, id: project.id);
        await tester.pumpAndSettle();
        expect(find.text('Current and Upcoming Events'), findsOneWidget);
        expect(find.text('Project lecture'), findsOneWidget);
        expect(find.text('Earlier lecture'), findsNothing);
        await tester.tap(find.text('Past Events'));
        await tester.pumpAndSettle();
        expect(find.text('Earlier lecture'), findsOneWidget);
        controller.navigate(WorkspaceView.today);
        await tester.pumpAndSettle();
        controller.navigate(WorkspaceView.project, id: project.id);
        await tester.pumpAndSettle();
        expect(find.text('Earlier lecture'), findsOneWidget);
        await tester.tap(find.text('Project lecture'));
        await tester.pumpAndSettle();
        expect(find.byType(EventEditor), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Title *'),
          'Revised lecture',
        );
        await tester.tap(find.text('Save event'));
        await tester.pumpAndSettle();
        expect(controller.view, WorkspaceView.project);
        expect(controller.scopeId, project.id);
        expect(
          (await controller.repository.events())
              .singleWhere((event) => event.title == 'Revised lecture')
              .projectId,
          project.id,
        );
        expect(find.text('Revised lecture'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.binding.setSurfaceSize(null);
      }
    },
  );

  testWidgets('cold task link wins over launch preference and opens exact ID', (
    tester,
  ) async {
    final first = await controller.repository.addTask(TaskDraft(title: 'Same'));
    final second = await controller.repository.addTask(
      TaskDraft(title: 'Same'),
    );
    await open(tester, link: mobileLink('task', id: second.id));
    expect(
      tester.widget<TaskEditor>(find.byType(TaskEditor)).task?.id,
      second.id,
    );
    expect(
      tester.widget<TaskEditor>(find.byType(TaskEditor)).task?.id,
      isNot(first.id),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('locked task link waits for unlock', (tester) async {
    final task = await controller.repository.addTask(
      TaskDraft(title: 'Private'),
    );
    final link = mobileLink('task', id: task.id);
    await open(tester, link: link, locked: true);
    expect(find.byType(TaskEditor), findsNothing);
    await open(tester, link: link);
    expect(
      tester.widget<TaskEditor>(find.byType(TaskEditor)).task?.id,
      task.id,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('calendar add link opens event editor with selected date', (
    tester,
  ) async {
    await open(tester, link: mobileLink('add-event', day: '2026-11-09'));
    final editor = tester.widget<EventEditor>(find.byType(EventEditor));
    expect(editor.event, isNull);
    expect(localDate(editor.initialDay), '2026-11-09');
    expect(find.byType(TaskEditor), findsNothing);
    expect(controller.view, WorkspaceView.calendar);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('same-title event link opens exact event, not task', (
    tester,
  ) async {
    final first = await controller.repository.addEvent(
      EventDraft(
        title: 'Same',
        startsAt: DateTime(2026, 11, 9, 9),
        endsAt: DateTime(2026, 11, 9, 10),
      ),
    );
    final second = await controller.repository.addEvent(
      EventDraft(
        title: 'Same',
        startsAt: DateTime(2026, 11, 9, 11),
        endsAt: DateTime(2026, 11, 9, 12),
      ),
    );
    await controller.repository.addTask(TaskDraft(title: 'Same'));
    await open(
      tester,
      link: mobileLink('event', id: second.id, day: '2026-11-09'),
    );
    final editor = tester.widget<EventEditor>(find.byType(EventEditor));
    expect(editor.event?.id, second.id);
    expect(editor.event?.id, isNot(first.id));
    expect(find.byType(TaskEditor), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('recurring event link preserves occurrence identity', (
    tester,
  ) async {
    final event = await controller.repository.addEvent(
      EventDraft(
        title: 'Recurring',
        startsAt: DateTime(2026, 11, 2, 9),
        endsAt: DateTime(2026, 11, 2, 10),
        repeat: const EventRepeat(kind: EventRepeatKind.weekly),
      ),
    );
    final occurrence = (await controller.repository.eventOccurrences(
      '2026-11-09',
      '2026-11-09',
    )).single;
    await open(
      tester,
      link: mobileLink(
        'event',
        id: event.id,
        day: '2026-11-09',
        nominal: occurrence.nominalDate,
      ),
    );
    final editor = tester.widget<EventEditor>(find.byType(EventEditor));
    expect(editor.event?.id, event.id);
    expect(editor.event?.nominalDate, occurrence.nominalDate);
    expect(localDate(editor.event!.startsAt), '2026-11-09');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('running link waits for unsaved task editor to close', (
    tester,
  ) async {
    final first = await controller.repository.addTask(
      TaskDraft(title: 'First'),
    );
    final second = await controller.repository.addTask(
      TaskDraft(title: 'Second'),
    );
    await open(tester, link: mobileLink('task', id: first.id));
    await tester.enterText(
      find.byKey(const ValueKey('task-title-field')),
      'Unsaved draft',
    );
    await open(tester, link: mobileLink('task', id: second.id));
    expect(
      tester.widget<TaskEditor>(find.byType(TaskEditor)).task?.id,
      first.id,
    );
    expect(find.text('Unsaved draft'), findsOneWidget);
    await tester.tap(find.byTooltip('Close details'));
    await tester.pumpAndSettle();
    expect(find.text('Discard unsaved changes?'), findsOneWidget);
    await tester.tap(find.text('Discard changes'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TaskEditor>(find.byType(TaskEditor)).task?.id,
      second.id,
    );
    expect(
      (await controller.repository.tasks())
          .singleWhere((t) => t.id == first.id)
          .title,
      'First',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final scenario in [
    (const Size(320, 640), 1.0, false, false),
    (const Size(390, 844), 1.5, true, true),
    (const Size(840, 500), 1.3, false, false),
  ]) {
    testWidgets(
      'mobile shell and calendar adapt at ${scenario.$1} / ${scenario.$2}',
      (tester) async {
        try {
          await open(
            tester,
            size: scenario.$1,
            scale: scenario.$2,
            rtl: scenario.$3,
            dark: scenario.$4,
          );
          expect(find.text('Your day, in focus'), findsNothing);
          expect(find.textContaining('planned tasks complete'), findsOneWidget);
          controller.navigate(WorkspaceView.calendar);
          await tester.pumpAndSettle();
          expect(find.text('Month'), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.binding.setSurfaceSize(null);
        }
      },
    );
  }

  testWidgets(
    'unpinned mobile view keeps one navigation menu and the pinned bar',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await open(tester, size: const Size(320, 640), scale: 1.5);
        controller.navigate(WorkspaceView.habits);
        await tester.pumpAndSettle();
        final bar = find.byKey(const ValueKey('pinned-navigation'));
        final menu = find.byTooltip('Open navigation menu');
        final tasks = find.byKey(const ValueKey('pinned-all'));
        expect(find.descendant(of: bar, matching: menu), findsNothing);
        expect(menu, findsOneWidget);
        expect(tester.getCenter(menu).dx, greaterThan(240));
        expect(tester.widget<Semantics>(tasks).properties.selected, isFalse);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

        await tester.tap(menu);
        await tester.pumpAndSettle();
        expect(
          tester.state<ScaffoldState>(find.byType(Scaffold)).isEndDrawerOpen,
          isTrue,
        );
        expect(controller.view, WorkspaceView.habits);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          tester.state<ScaffoldState>(find.byType(Scaffold)).isEndDrawerOpen,
          isFalse,
        );
        await tester.tap(tasks);
        await tester.pumpAndSettle();
        expect(controller.view, WorkspaceView.all);
        expect(tester.widget<Semantics>(tasks).properties.selected, isTrue);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.binding.setSurfaceSize(null);
      }
    },
  );

  testWidgets('new task protects Back edits and saves with notifications off', (
    tester,
  ) async {
    try {
      await open(tester);
      await tester.tap(find.byTooltip('New task'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('task-title-field')),
        'Mobile task',
      );
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard unsaved changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskEditor), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Create task'));
      await tester.pumpAndSettle();
      final saved = await controller.repository.tasks();
      expect(saved.single.title, 'Mobile task');
      expect(saved.single.notification.enabled, isFalse);
      expect(find.byType(TaskEditor), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.binding.setSurfaceSize(null);
    }
  });

  testWidgets('mobile task completion uses shared persistent rules', (
    tester,
  ) async {
    await controller.addTask(
      TaskDraft(title: 'Check this', scheduledDate: localDate(DateTime.now())),
    );
    try {
      await open(tester);
      await tester.tap(find.byTooltip('Actions for Check this'));
      await tester.pumpAndSettle();
      expect(find.text('Start task timer').hitTestable(), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      final saved = await controller.repository.tasks();
      expect(saved.single.status, TaskStatus.completed);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.binding.setSurfaceSize(null);
    }
  });

  testWidgets(
    'narrow Inbox clears the Add button and Edit keeps help reachable',
    (tester) async {
      const lastTitle =
          'Task 19 with a long title to exercise wrapping in Inbox';
      for (var index = 0; index < 20; index++) {
        final title = index == 19
            ? lastTitle
            : 'Task ${index.toString().padLeft(2, '0')}';
        await controller.repository.addTask(TaskDraft(title: title));
      }
      await controller.refresh();
      controller.setSort(TaskSort.title);
      try {
        final rowActions = find.byTooltip('Actions for $lastTitle');
        Future<void> scrollToLastRow() async {
          controller.navigate(WorkspaceView.inbox);
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            rowActions,
            360,
            scrollable: find.byType(Scrollable).first,
            maxScrolls: 50,
          );
          final list = tester.state<ScrollableState>(
            find.byType(Scrollable).first,
          );
          list.position.jumpTo(list.position.maxScrollExtent);
          await tester.pumpAndSettle();
        }

        await open(tester);
        await scrollToLastRow();
        expect(rowActions.hitTestable(), findsOneWidget);
        expect(
          tester.getBottomLeft(rowActions).dy,
          lessThan(tester.getTopLeft(find.byType(FloatingActionButton)).dy),
        );
        await open(tester, size: const Size(320, 640), scale: 1.5);
        await scrollToLastRow();
        expect(find.byType(FloatingActionButton), findsNothing);
        expect(find.byTooltip('New task').hitTestable(), findsOneWidget);
        expect(rowActions.hitTestable(), findsOneWidget);
        expect(
          tester.getBottomLeft(rowActions).dy,
          lessThan(
            tester
                .getTopLeft(find.byKey(const ValueKey('pinned-navigation')))
                .dy,
          ),
        );
        await tester.tap(rowActions);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit task'));
        await tester.pumpAndSettle();
        final editor = find.byType(TaskEditor);
        final help = find.text('Checklist and subtask edits save immediately.');
        await tester.scrollUntilVisible(
          help,
          150,
          scrollable: find
              .descendant(of: editor, matching: find.byType(Scrollable))
              .first,
        );
        await tester.pumpAndSettle();
        expect(help.hitTestable(), findsOneWidget);
        final save = find.widgetWithText(FilledButton, 'Save changes');
        expect(save.hitTestable(), findsOneWidget);
        expect(
          tester.getBottomLeft(help).dy,
          lessThan(tester.getTopLeft(save).dy),
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.binding.setSurfaceSize(null);
      }
    },
  );

  testWidgets(
    'mobile task row highlights overdue tasks with warning icon and error text',
    (tester) async {
      final today = localDate(DateTime.now());
      final yesterday = localDate(
        DateTime.now().subtract(const Duration(days: 1)),
      );
      final tomorrow = localDate(DateTime.now().add(const Duration(days: 1)));
      await controller.addTask(
        TaskDraft(
          title: 'Overdue task',
          scheduledDate: today,
          deadlineDate: yesterday,
        ),
      );
      await controller.addTask(
        TaskDraft(
          title: 'Future task',
          scheduledDate: today,
          deadlineDate: tomorrow,
        ),
      );
      try {
        await open(tester);
        await tester.pumpAndSettle();

        // Overdue task displays warning amber icon with 'Overdue' semantic label
        final overdueWarningFinder = find.byWidgetPredicate(
          (w) =>
              w is Icon &&
              w.icon == Icons.warning_amber_rounded &&
              w.semanticLabel == 'Overdue',
        );
        expect(overdueWarningFinder, findsOneWidget);

        // Overdue task subtitle contains 'Overdue · Due'
        expect(find.textContaining('Overdue · Due'), findsOneWidget);

        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.binding.setSurfaceSize(null);
      }
    },
  );

  testWidgets(
    'mobile settings expose daily reminders and independent navigation',
    (tester) async {
      try {
        await open(tester, size: const Size(320, 640), scale: 1.3);
        final context = tester.element(find.byType(MobileWorkspace));
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => MobileSettings(
              store: MobilePreferenceStore(File('${root.path}/mobile.json')),
              preferences: const MobilePreferences(),
              onChanged: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        final list = find
            .descendant(
              of: find.byType(MobileSettings),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Notifications and privacy'),
          250,
          scrollable: list,
        );
        await tester.tap(find.text('Notifications and privacy'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Daily summary and due reminders'),
          150,
          scrollable: list,
        );
        expect(find.text('Daily summary and due reminders'), findsOneWidget);
        expect(find.text('Support Todorbit'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Open navigation menu'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Support Todorbit'),
          200,
          scrollable: find
              .descendant(
                of: find.byType(Drawer),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.tap(find.text('Support Todorbit'));
        await tester.pumpAndSettle();
        expect(find.text('Enjoying Todorbit?'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.binding.setSurfaceSize(null);
      }
    },
  );

  for (final view in [
    WorkspaceView.habits,
    WorkspaceView.goals,
    WorkspaceView.reports,
    WorkspaceView.contributors,
  ]) {
    testWidgets('mobile ${view.name} stays usable on a small phone', (
      tester,
    ) async {
      try {
        await open(tester, size: const Size(320, 640), scale: 1.5);
        controller.navigate(view);
        await tester.pumpAndSettle();
        if (view == WorkspaceView.habits || view == WorkspaceView.goals) {
          expect(find.byType(FloatingActionButton), findsNothing);
          await tester.tap(find.byTooltip('Workspace actions'));
          await tester.pumpAndSettle();
          final add = find.text('New task');
          expect(add.hitTestable(), findsOneWidget);
          await tester.tap(add);
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('task-title-field')),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.binding.setSurfaceSize(null);
      }
    });
  }
  for (final dialog in <Widget>[
    const ThemeDialog(),
    const TaskViewSettingsDialog(),
    const TemplatesDialog(),
    const AdvancedSearchDialog(),
  ]) {
    testWidgets(
      'mobile ${dialog.runtimeType} adapts to touch width and text scaling',
      (tester) async {
        try {
          await open(tester, size: const Size(320, 640), scale: 1.3);
          final context = tester.element(find.byType(MobileWorkspace));
          showDialog<void>(context: context, builder: (_) => dialog);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.binding.setSurfaceSize(null);
        }
      },
    );
  }

  testWidgets(
    'Upcoming groups by planned day, subtask targets stay >=48dp with priority token, and blank search shows normal empty state',
    (tester) async {
      try {
        final tomorrow = DateTime.now().add(const Duration(days: 1));
        final parent = await controller.repository.addTask(
          TaskDraft(
            title: 'Parent planned task',
            scheduledDate: localDate(tomorrow),
          ),
        );
        await controller.repository.addSubtask(
          parent,
          TaskDraft(
            title: 'Subtask urgent item',
            priority: 3,
            scheduledDate: localDate(tomorrow),
          ),
        );
        await controller.refresh();
        await open(tester, size: const Size(360, 760), dark: true);
        controller.navigate(WorkspaceView.upcoming);
        await tester.pumpAndSettle();

        final expectedHeader = MaterialLocalizations.of(
          tester.element(find.byType(MobileWorkspace)),
        ).formatFullDate(tomorrow);
        expect(find.text(expectedHeader), findsOneWidget);

        // Subtask priority icon uses priorityHigh token and action target >= 48dp.
        final subtaskFlag = tester.widget<Icon>(find.byIcon(Icons.flag));
        expect(subtaskFlag.color, TodorbitThemeTokens.dark().priorityHigh);
        final actionBtn = find.byTooltip('Actions for Subtask urgent item');
        expect(tester.getSize(actionBtn).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(actionBtn).height, greaterThanOrEqualTo(48));

        // Scoped view with event + active search with empty query should NOT show empty-search copy.
        final cat = await controller.repository.addCategory('Empty Cat');
        final now = DateTime.now();
        await controller.repository.addEvent(
          EventDraft(
            title: 'Scoped cat event',
            startsAt: now,
            endsAt: now.add(const Duration(hours: 1)),
            categoryId: cat.id,
          ),
        );
        await controller.refresh();
        await tester.tap(find.byTooltip('Search tasks and events'));
        await tester.pumpAndSettle();
        controller.navigate(WorkspaceView.category, id: cat.id);
        await tester.pumpAndSettle();
        expect(find.text('No tasks here yet'), findsOneWidget);
        expect(find.text('No matching tasks'), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.binding.setSurfaceSize(null);
      }
    },
  );
}
