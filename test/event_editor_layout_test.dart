import 'support/editor_disclosure.dart';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/app_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/features/calendar/event_editor.dart';
import 'package:life_manager/features/shared/anchored_select_field.dart';
import 'package:life_manager/features/shared/event_color_picker.dart';
import 'package:life_manager/features/shared/weekdays.dart';

void main() {
  testWidgets('future event edits preserve the repeat interval', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 700));
    final db = AppDatabase(NativeDatabase.memory());
    final repo = LifeRepository(db);
    final controller = AppController(repo);
    try {
      final first = await repo.addEvent(
        EventDraft(
          title: 'Seminar',
          startsAt: DateTime(2026, 10, 19, 9),
          endsAt: DateTime(2026, 10, 19, 10),
          repeat: const EventRepeat(kind: EventRepeatKind.daily, interval: 3),
        ),
      );
      final occurrence = (await repo.eventOccurrences(
        '2026-10-22',
        '2026-10-23',
      )).single;
      await controller.refresh();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => controller)],
          child: MaterialApp(
            home: Scaffold(
              body: EventEditor(
                event: occurrence,
                initialDay: occurrence.startsAt.toLocal(),
                onClose: () {},
                protectUnsavedEdits: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final title = find.widgetWithText(TextField, 'Title *');
      await tester.enterText(title, 'Unsaved occurrence title');
      await tester.tap(find.text('This + future'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(title).controller!.text,
        'Unsaved occurrence title',
      );
      await tester.enterText(title, 'Seminar');
      await tester.tap(find.text('This + future'));
      await tester.pumpAndSettle();
      await tester.enterText(title, 'Updated seminar');
      await tester.tap(find.text('Save event'));
      await tester.pumpAndSettle();
      final generations = await repo.events();
      expect(
        generations.singleWhere((event) => event.id == first.id).title,
        'Seminar',
      );
      expect(
        generations
            .singleWhere((event) => event.id != first.id)
            .repeat
            ?.interval,
        3,
      );
      expect(
        (await repo.eventOccurrences(
          '2026-10-22',
          '2026-10-27',
        )).map((event) => event.nominalDate),
        ['2026-10-22', '2026-10-25'],
      );
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await db.close();
      await tester.binding.setSurfaceSize(null);
    }
  });

  testWidgets(
    'event form keeps focused title label inside dialog and opens category below',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 750));
      final db = AppDatabase(NativeDatabase.memory());
      final repo = LifeRepository(db);
      await repo.addCategory('Class');
      final controller = AppController(repo);
      await controller.refresh();
      final now = DateTime.now();
      try {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appControllerProvider.overrideWith((ref) => controller),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Center(
                  child: Dialog(
                    child: SizedBox(
                      width: 500,
                      height: 630,
                      child: EventEditor(
                        initialDay: DateTime(now.year, now.month, now.day),
                        onClose: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final title = find.widgetWithText(TextField, 'Title *');
        expect(title, findsOneWidget);
        await tester.tap(title);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('Title *')).dy,
          greaterThan(tester.getTopLeft(find.byType(Dialog)).dy),
        );
        await tester.enterText(title, 'Lecture');
        await expandEditorSection(
          tester,
          'Organization and appearance',
          editor: EventEditor,
        );
        final trigger = find.widgetWithText(
          AnchoredSelectField<String?>,
          'Category',
        );
        await tester.ensureVisible(trigger);
        await tester.pumpAndSettle();
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        final item = find.text('Class').last;
        expect(
          tester.getTopLeft(item).dy,
          greaterThan(tester.getTopLeft(trigger).dy),
        );
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(find.text('Class'), findsOneWidget);
        await expandEditorSection(tester, 'Details', editor: EventEditor);
        await tester.tap(find.byTooltip('Add detail'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'Room'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Room'),
          'Room 204',
        );
        await tester.ensureVisible(find.text('Save event'));
        await tester.tap(find.text('Save event'));
        await tester.pumpAndSettle();
        expect(controller.events.single.details.single.value, 'Room 204');
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await db.close();
        await tester.binding.setSurfaceSize(null);
      }
    },
  );

  testWidgets('compact Android form keeps close and save above the IME', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 740);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    final db = AppDatabase(NativeDatabase.memory());
    final controller = AppController(LifeRepository(db));
    await controller.refresh();
    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => controller)],
          child: MaterialApp(
            theme: ThemeData(platform: TargetPlatform.android),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Scaffold(
              body: EventEditor(
                initialDay: DateTime(2026, 11, 24, 9),
                protectUnsavedEdits: true,
                onClose: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final title = find.widgetWithText(TextField, 'Title *');
      await tester.enterText(title, 'Event draft with the keyboard open');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();

      expect(find.byTooltip('Close').hitTestable(), findsOneWidget);
      expect(find.text('Save event').hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(find.text('Save event')).dy, lessThan(460));
      expect(
        tester.widget<TextField>(title).controller!.text,
        'Event draft with the keyboard open',
      );
      expect(controller.events, isEmpty);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await db.close();
    }
  });

  testWidgets('weekday selector fits seven equal controls in a narrow row', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 300));
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: WeekdayPickerRow(
                firstWeekday: DateTime.sunday,
                selected: const {7, 1},
                onSelected: (_, _) {},
              ),
            ),
          ),
        ),
      );
      final row = find.byType(WeekdayPickerRow);
      final cells = find.descendant(of: row, matching: find.byType(Expanded));
      expect(cells, findsNWidgets(7));
      final widths = cells
          .evaluate()
          .map((element) => tester.getSize(find.byWidget(element.widget)).width)
          .toList();
      expect(widths.every((width) => (width - widths.first).abs() < 1), isTrue);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.binding.setSurfaceSize(null);
    }
  });

  testWidgets('custom color dialog closes without using a disposed field', (
    tester,
  ) async {
    int? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selected = await chooseEventColor(context, 0xFF5365B5);
              },
              child: const Text('Choose color'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Choose color'));
    await tester.pumpAndSettle();
    expect(find.text('Primary'), findsOneWidget);
    expect(find.text('Accent'), findsOneWidget);
    expect(find.text('Wheel'), findsOneWidget);
    await tester.tap(find.text('Accent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Primary'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wheel'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'HEX color'),
      '#12AB34',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use color'));
    await tester.pumpAndSettle();
    expect(selected, 0xFF12AB34);
    expect(tester.takeException(), isNull);
  });
}
