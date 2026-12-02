import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/app_controller.dart';
import 'package:life_manager/app/privacy_manager.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/backup_service.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/data/privacy_store.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/domain/smart_import/import_document.dart';
import 'package:life_manager/features/shared/app_theme.dart';
import 'package:life_manager/features/calendar/calendar_week_view.dart';
import 'package:life_manager/domain/appearance.dart';
import 'package:life_manager/features/shared/editor_title_field.dart';
import 'package:life_manager/features/smart_import/smart_import_workspace.dart';

import 'support/uiux_review_capture.dart';

void main() {
  for (final small in [false, true]) {
    testWidgets(
      'Smart Import shares its draft and closes its dialogs on lock (${small ? 'compact' : 'wide'})',
      (tester) async {
        final fixture = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('todorbit-preview-test-'),
        ))!;
        final database = AppDatabase(NativeDatabase.memory());
        addTearDown(database.close);
        final app = AppController(
          LifeRepository(database),
          backupService: BackupService(File('${fixture.path}/preview.sqlite')),
        );
        final privacy = (await tester.runAsync(
          () async => PrivacyManager(
            PrivacyStore(File('${fixture.path}/privacy.json')),
            const PrivacySettings(enabled: true, lockOnLaunch: false),
          ),
        ))!;
        addTearDown(() async {
          await privacy.shutdown();
          privacy.dispose();
          app.dispose();
          await fixture.delete(recursive: true);
        });
        // Measure label width with the same fonts used in the preview captures.
        await tester.runAsync(loadReviewFonts);
        final viewport = small ? 'compact-dark' : 'wide-light';

        final today = DateTime.now();
        final start = DateTime(today.year, today.month, today.day, 10);
        final end = start.add(const Duration(hours: 1));
        await tester.runAsync(() async {
          await app.repository.addEvent(
            EventDraft(title: 'Existing seminar', startsAt: start, endsAt: end),
          );
          await app.smartImport!.create(
            ImportDocument(
              title: 'Preview class',
              rows: [
                ImportRow(ImportKind.event, 'lesson', {
                  'title': 'Proposed lecture',
                  'startsAt': start.toUtc().toIso8601String(),
                  'endsAt': end.toUtc().toIso8601String(),
                }),
                if (small) ...[
                  ImportRow(ImportKind.task, 'reading', {
                    'title': 'Independent reading',
                  }),
                  ImportRow(ImportKind.task, 'practice', {
                    'title': 'Practice exercises',
                  }),
                ],
              ],
            ),
          );
        });
        final size = small ? const Size(320, 700) : const Size(1260, 840);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme:
                buildAppTheme(
                  small ? Brightness.dark : Brightness.light,
                  small ? ThemePalette.dark : ThemePalette.light,
                  android: small,
                ).copyWith(
                  platform: small
                      ? TargetPlatform.android
                      : TargetPlatform.windows,
                ),
            builder: (context, child) => RepaintBoundary(
              key: reviewCaptureKey,
              child: MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(small ? 1.5 : 1)),
                child: child!,
              ),
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () {
                    openSmartImportPreview(context, app: app, privacy: privacy);
                  },
                  child: const Text('Open test preview'),
                ),
              ),
            ),
          ),
        );
        Future<void> tapAndWait(String label) async {
          await tester.runAsync(() async {
            await tester.tap(find.text(label));
            for (var attempt = 0; attempt < 10; attempt++) {
              await tester.pump(const Duration(milliseconds: 100));
              await Future<void>.delayed(const Duration(milliseconds: 35));
            }
          });
        }

        await tapAndWait('Open test preview');
        expect(find.text('Preview class'), findsOneWidget);
        for (final identifier in [
          'smart_import.workspace',
          'smart_import.preview.list',
          'smart_import.preview.calendar',
          'smart_import.review',
        ]) {
          expect(find.bySemanticsIdentifier(identifier), findsOneWidget);
        }
        const originalTitle = 'Proposed lecture';
        const revisedTitle = 'Revised lecture';
        final title = small ? originalTitle : revisedTitle;
        expect(find.text(originalTitle), findsOneWidget);
        final close = find.byTooltip('Close Smart Import');
        expect(close, findsOneWidget);
        expect(
          tester.getSemantics(close).getSemanticsData().tooltip,
          'Close Smart Import',
        );
        await captureReview(tester, 'smart-import-$viewport-list');
        if (!small) {
          await tapAndWait(originalTitle);
          await tester.enterText(
            find.descendant(
              of: find.byType(EditorTitleField),
              matching: find.byType(EditableText),
            ),
            revisedTitle,
          );
          await tapAndWait('Save to draft');
          expect(app.smartImport!.current.plan!.rows.single.title, title);
        }
        await tapAndWait('Calendar');
        if (small) {
          final unscheduled = find.text('Unscheduled');
          await tester.ensureVisible(unscheduled);
          await tester.pumpAndSettle();
          await tester.tap(unscheduled);
          await tester.pumpAndSettle();
          addTearDown(tester.view.resetViewInsets);
          tester.view.viewInsets = const FakeViewPadding(bottom: 260);
          await tester.pumpAndSettle();
          final searchLabel = find.text('Search tasks');
          expect(searchLabel, findsOneWidget);
          final label = tester.renderObject<RenderParagraph>(searchLabel);
          expect(
            label.didExceedMaxLines,
            isFalse,
            reason: 'The search label must fit with the simulated keyboard and enlarged text.',
          );
          expect(find.text('Independent reading'), findsOneWidget);
          expect(find.text('Practice exercises'), findsOneWidget);
          await captureReview(tester, 'smart-import-$viewport-unscheduled-ime');
          final searchField = find.ancestor(
            of: searchLabel,
            matching: find.byType(TextField),
          );
          await tester.enterText(searchField, 'READING');
          await tester.pumpAndSettle();
          expect(find.text('Independent reading'), findsOneWidget);
          expect(find.text('Practice exercises'), findsNothing);
          expect(tester.takeException(), isNull);
          tester.view.resetViewInsets();
          Navigator.of(tester.element(searchLabel)).pop();
          await tester.pumpAndSettle();
        }
        if (small) {
          final agenda = find.byKey(const PageStorageKey('import-agenda'));
          await tester.scrollUntilVisible(
            find.textContaining('Existing seminar'),
            100,
            scrollable: find
                .descendant(of: agenda, matching: find.byType(Scrollable))
                .first,
          );
        }
        expect(find.textContaining('Existing seminar'), findsWidgets);
        expect(find.textContaining(title), findsWidgets);
        await captureReview(tester, 'smart-import-$viewport-calendar');
        if (!small) {
          Focus.of(tester.element(find.text('Calendar'))).requestFocus();
          await tester.pump();
          final week = tester.widget<CalendarWeekView>(
            find.byType(CalendarWeekView),
          );
          final card = find.bySemanticsLabel(RegExp('Event, Proposed.*$title'));
          final spot = tester.getCenter(card);
          final drag = await tester.startGesture(
            spot,
            kind: PointerDeviceKind.mouse,
          );
          await tester.pump();
          await drag.moveBy(const Offset(24, 0));
          await tester.pump();
          await drag.moveBy(const Offset(32, 0));
          await tester.pump();
          expect(week.interactionController.isDragging, isTrue);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pump();
          expect(week.interactionController.isDragging, isFalse);
          await drag.up();
          await tester.pumpAndSettle();
          expect(
            app.smartImport!.current.plan!.rows.first.instant('startsAt'),
            start.toUtc(),
          );
        }
        await tester.tap(find.text('List'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
        expect(find.byType(EditableText), findsWidgets);
        if (!small) {
          await tester.tap(find.byTooltip('Remove from draft'));
          await tester.pumpAndSettle();
          expect(find.text('Remove items'), findsOneWidget);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(find.text(title), findsOneWidget);
          await tester.tap(find.text(title));
          await tester.pumpAndSettle();
        }
        expect(
          (await tester.runAsync(app.repository.events))!.single.title,
          'Existing seminar',
        );
        expect(await tester.runAsync(app.repository.tasks), isEmpty);
        await captureReview(tester, 'smart-import-$viewport-editor');
        await tester.runAsync(privacy.lock);
        await tester.pumpAndSettle();
        expect(find.text('Open test preview'), findsOneWidget);
        expect(find.text('Preview class'), findsNothing);
        expect(find.text(title), findsNothing);
        expect(app.smartImport!.current.plan!.rows.first.id, 'lesson');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
