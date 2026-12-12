import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/features/workspace/checklist_item_dialog.dart';
import 'package:life_manager/features/shared/checklist_entry.dart';
import 'package:life_manager/features/shared/app_spacing.dart';
import 'package:life_manager/features/workspace/task_composition_section.dart';
import 'package:life_manager/domain/task_view_preferences.dart';

void main() {
  const longText =
      'Write a clear checklist sentence that stays readable in a narrow task panel and can be expanded to reveal all of its details.';

  testWidgets('checklist text can be selected and copied without editing', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    await tester.binding.setSurfaceSize(const Size(700, 400));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChecklistItemRow(
            title: longText,
            display: CompositionTextDisplay.full,
            done: false,
            onChanged: (_) {},
            onEdit: () {},
            onMoveUp: null,
            onMoveDown: null,
            onRemove: () {},
          ),
        ),
      ),
    );
    await tester.longPress(find.text(longText));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump(const Duration(milliseconds: 300));
    expect(copied, isNotEmpty);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
    'checklist row stays readable and expands at narrow and wide widths',
    (tester) async {
      for (final width in [310.0, 700.0]) {
        await tester.binding.setSurfaceSize(Size(width, 500));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: MediaQuery(
                  data: const MediaQueryData(
                    textScaler: TextScaler.linear(1.5),
                  ),
                  child: ChecklistItemRow(
                    title: longText,
                    done: false,
                    onChanged: (_) {},
                    onEdit: () {},
                    onMoveUp: null,
                    onMoveDown: null,
                    onRemove: () {},
                    dragHandle: const SizedBox.square(
                      key: ValueKey('checklist-drag'),
                      dimension: AppLayout.minTapTarget,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final text = tester.widget<Text>(find.text(longText));
        expect(text.maxLines, 2);
        expect(text.overflow, TextOverflow.ellipsis);
        expect(find.byType(SelectionArea), findsOneWidget);
        if (width == 310) {
          final expand = find.byTooltip('Expand checklist item');
          final handle = find.byKey(const ValueKey('checklist-drag'));
          expect(tester.getCenter(expand).dx, tester.getCenter(handle).dx);
          final handleBottom = tester.getBottomLeft(handle).dy;
          expect(
            tester.getTopLeft(expand).dy,
            inInclusiveRange(handleBottom, handleBottom + AppSpacing.small),
          );
          await tester.tap(expand);
          await tester.pumpAndSettle();
          expect(tester.widget<Text>(find.text(longText)).maxLines, isNull);
          expect(
            tester.getCenter(find.byTooltip('Collapse checklist item')).dx,
            tester.getCenter(handle).dx,
          );
          await tester.ensureVisible(find.byTooltip('Collapse checklist item'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Collapse checklist item'));
          await tester.pumpAndSettle();
          expect(tester.widget<Text>(find.text(longText)).maxLines, 2);
        }
        expect(
          find.byTooltip('Checklist actions for $longText'),
          findsOneWidget,
        );
      }
      await tester.binding.setSurfaceSize(null);
    },
  );

  testWidgets('full checklist preference shows all selectable text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(310, 500));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChecklistItemRow(
            title: longText,
            display: CompositionTextDisplay.full,
            done: false,
            onChanged: (_) {},
            onEdit: () {},
            onMoveUp: null,
            onMoveDown: null,
            onRemove: () {},
          ),
        ),
      ),
    );
    expect(tester.widget<Text>(find.text(longText)).maxLines, isNull);
    expect(find.byType(SelectionArea), findsOneWidget);
    expect(find.byTooltip('Expand checklist item'), findsNothing);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
    'multiline entry grows to three lines and submits with desktop Enter',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final submitted = <String>[];
      final field = find.byType(TextField);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.windows),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ChecklistEntry(
                fieldKey: const ValueKey('entry'),
                controller: controller,
                tooltip: 'Add checklist item',
                onAdd: () {
                  submitted.add(controller.text);
                  controller.clear();
                },
              ),
            ),
          ),
        ),
      );
      final initialHeight = tester.getSize(field).height;
      await tester.enterText(field, 'First line');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(controller.text, 'First line\n');
      expect(tester.getSize(field).height, greaterThan(initialHeight));
      await tester.enterText(field, 'A\nB\nC');
      await tester.pumpAndSettle();
      final threeLines = tester.getSize(field).height;
      final overflow = List.filled(20, longText).join(' ');
      await tester.enterText(field, overflow);
      await tester.pumpAndSettle();
      expect(tester.getSize(field).height, threeLines);

      controller.value = const TextEditingValue(
        text: 'composing',
        selection: TextSelection.collapsed(offset: 9),
        composing: TextRange(start: 0, end: 9),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(submitted, isEmpty);
      await tester.enterText(field, 'A\nB');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(submitted, ['A\nB']);
      expect(tester.getSize(field).height, initialHeight);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
      await tester.enterText(field, 'Submitted with Add');
      await tester.tap(
        find.byTooltip('Add checklist item'),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(submitted, ['A\nB', 'Submitted with Add']);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'checklist editor width follows viewport and stays fixed while typing',
    (tester) async {
      for (final width in [340.0, 900.0]) {
        await tester.binding.setSurfaceSize(Size(width, 600));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => editChecklistItem(
                    context,
                    title: 'Edit checklist item',
                    initialValue: 'Short',
                    spellCheckEnabled: false,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final surface = find.byKey(const ValueKey('checklist-dialog-surface'));
        final before = tester.getSize(surface).width;
        await tester.enterText(find.byType(TextField), longText);
        await tester.pumpAndSettle();
        expect(tester.getSize(surface).width, before);
        expect(before, lessThan(width));
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      }
      await tester.binding.setSurfaceSize(null);
    },
  );
}
