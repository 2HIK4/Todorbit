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
import 'package:life_manager/domain/smart_import/import_plan.dart';
import 'package:life_manager/features/calendar/calendar_contracts.dart';
import 'package:life_manager/features/calendar/calendar_models.dart';
import 'package:life_manager/features/shared/app_theme.dart';
import 'package:life_manager/features/shared/app_theme_tokens.dart';
import 'package:life_manager/features/calendar/calendar_week_view.dart';
import 'package:life_manager/domain/appearance.dart';
import 'package:life_manager/features/shared/editor_title_field.dart';
import 'package:life_manager/features/smart_import/import_row_editor.dart';
import 'package:life_manager/features/smart_import/smart_import_host.dart';
import 'package:life_manager/features/smart_import/smart_import_workspace.dart';
import 'package:life_manager/platform/smart_import_files.dart';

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
        await tester.tap(
          find.bySemanticsIdentifier('smart_import.preview.list'),
        );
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

  testWidgets(
    'clean editor closes without confirmation; dirty editor prompts',
    (tester) async {
      final row = ImportRow(ImportKind.session, 'sess-1', const {});
      final plan = ImportPlan(
        ImportContent(ImportDocument(title: 'Draft', rows: [row])),
        [ImportReviewRow(0, row, true, row.fields)],
        const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showImportRowEditor(
                  context,
                  plan: plan,
                  row: row,
                  heading: 'Schedule work',
                  anchor: DateTime(2099, 3, 16, 10),
                  estimate: 30,
                ),
                child: const Text('Open editor'),
              ),
            ),
          ),
        ),
      );

      // 1. Clean close -> no confirmation dialog.
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      expect(find.text('Schedule work'), findsOneWidget);
      await tester.tap(find.byTooltip('Close editor'));
      await tester.pumpAndSettle();
      expect(find.text('Discard unsaved edits?'), findsNothing);
      expect(find.text('Schedule work'), findsNothing);

      // 2. Dirty close -> confirmation dialog appears.
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'edited-source-id');
      await tester.pump();
      await tester.tap(find.byTooltip('Close editor'));
      await tester.pumpAndSettle();
      expect(find.text('Discard unsaved edits?'), findsOneWidget);
      await tester.tap(find.text('Discard edits'));
      await tester.pumpAndSettle();
      expect(find.text('Schedule work'), findsNothing);
    },
  );

  test('CalendarItem keeps title clean while preserving semanticSummary', () {
    final existing = CalendarItem(
      id: 'e1',
      title: 'Team Sync',
      kind: CalendarItemKind.event,
      origin: CalendarItemOrigin.existing,
    );
    final proposed = CalendarItem(
      id: 'p1',
      title: 'New Lecture',
      kind: CalendarItemKind.event,
      origin: CalendarItemOrigin.proposed,
      hasDraftIssue: true,
    );
    expect(existing.displayTitle, 'Team Sync');
    expect(existing.semanticSummary, 'Existing (read-only): Team Sync');
    expect(proposed.displayTitle, 'New Lecture');
    expect(proposed.semanticSummary, 'Proposed (needs review): New Lecture');
  });

  testWidgets(
    'SmartImportHost shows global drop overlay, opens while inactive, and stabilizes guidance dialog',
    (tester) async {
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('si_host_ux_'),
      ))!;
      final db = AppDatabase(NativeDatabase.memory());
      final app = AppController(
        LifeRepository(db),
        backupService: BackupService(File('${dir.path}/life.sqlite')),
      );
      final privacy = (await tester.runAsync(
        () async => PrivacyManager(
          PrivacyStore(File('${dir.path}/privacy.json')),
          const PrivacySettings(enabled: false, lockOnLaunch: false),
        ),
      ))!;
      addTearDown(() async {
        await privacy.shutdown();
        privacy.dispose();
        app.dispose();
        await db.close();
        try {
          await dir.delete(recursive: true);
        } on FileSystemException {
          // Windows may briefly hold temp directory handles during async teardown.
        }
      });
      final routes = RouteObserver<ModalRoute<dynamic>>();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      final sampleDoc = ImportDocument(
        title: 'Dropped Plan',
        rows: [
          ImportRow(ImportKind.task, 't1', const {'title': 'Dropped Task'}),
        ],
      );
      final files = _FakeSmartImportFiles(sampleDoc);

      String? copiedText;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [routes],
          home: SmartImportHost(
            app: app,
            privacy: privacy,
            routes: routes,
            files: files,
            child: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => handleSmartImportMenu(
                    context,
                    'smart-import:${SmartImportAction.guidance.name}',
                  ),
                  child: const Text('Open guidance'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Guidance dialog selector stability and Copy document.
      await tester.tap(find.text('Open guidance'));
      await tester.pumpAndSettle();
      final chipFinder = find.widgetWithText(ChoiceChip, 'v2 Schema');
      final chipRectBefore = tester.getRect(chipFinder);
      await tester.tap(chipFinder);
      await tester.pumpAndSettle();
      final chipRectAfter = tester.getRect(chipFinder);
      expect(chipRectAfter, chipRectBefore);
      await tester.tap(find.text('Copy document'));
      await tester.pumpAndSettle();
      expect(copiedText, contains('urn:todorbit:import:v2'));
      await tester.pageBack();
      await tester.pumpAndSettle();

      // 2. Global drop overlay on hover and clear on leave.
      await messenger.handlePlatformMessage(
        'life_manager/file_drop',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('hover', {
            'x': 100.0,
            'y': 100.0,
            'files': [r'C:\tmp\weekly-plan.todorbit'],
          }),
        ),
        (_) {},
      );
      await tester.pump();
      expect(find.text('Drop to import'), findsOneWidget);
      expect(find.text('weekly-plan.todorbit'), findsOneWidget);

      await messenger.handlePlatformMessage(
        'life_manager/file_drop',
        const StandardMethodCodec().encodeMethodCall(const MethodCall('leave')),
        (_) {},
      );
      await tester.pump();
      expect(find.text('Drop to import'), findsNothing);

      // 3. Inactive lifecycle (unfocused window on Explorer drop) still opens preview.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      await files.triggerAvailable();
      for (
        var i = 0;
        i < 40 && find.text('Dropped Task').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Dropped Task'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Graphite neutral theme preserves bright blue proposed vs gray existing distinction and desktop list hierarchy',
    (tester) async {
      final fixture = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('todorbit-graphite-preview-'),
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
          const PrivacySettings(enabled: false, lockOnLaunch: false),
        ),
      ))!;
      addTearDown(() async {
        await privacy.shutdown();
        privacy.dispose();
        app.dispose();
        try {
          await fixture.delete(recursive: true);
        } on FileSystemException {
          // Ignore transient Windows temp directory handle lock.
        }
      });
      await tester.runAsync(loadReviewFonts);

      final today = DateTime.now();
      final dayStr =
          '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      final start = DateTime(today.year, today.month, today.day, 10);
      final end = start.add(const Duration(hours: 1));
      final pStart = DateTime(today.year, today.month, today.day, 14);
      final pEnd = pStart.add(const Duration(hours: 1));

      await tester.runAsync(() async {
        await app.repository.addTask(
          TaskDraft(title: 'Existing live task', scheduledDate: dayStr),
        );
        await app.repository.addEvent(
          EventDraft(
            title: 'Existing live event',
            startsAt: start,
            endsAt: end,
          ),
        );
        await app.smartImport!.create(
          ImportDocument(
            protocolVersion: 2,
            title: 'Weekly Engineering Sprint',
            rows: [
              ImportRow(ImportKind.category, 'cat-eng', const {
                'title': 'Engineering',
              }),
              ImportRow(ImportKind.project, 'proj-core', const {
                'title': 'Core Platform',
                'categoryId': 'cat-eng',
              }),
              ImportRow(ImportKind.task, 'task-outline', {
                'title': 'Draft architecture outline',
                'projectId': 'proj-core',
                'priority': 2,
                'scheduledDay': dayStr,
                'resources': [
                  {'title': 'Spec', 'url': 'https://example.com/spec'},
                ],
              }),
              ImportRow(ImportKind.task, 'task-sub', const {
                'title': 'Write schema migration',
                'parentId': 'task-outline',
                'projectId': 'proj-core',
              }),
              ImportRow(ImportKind.task, 'task-ship', {
                'title': 'Publish Dev build',
                'projectId': 'proj-core',
                'priority': 3,
                'scheduledDay': dayStr,
                'dependsOn': ['task-outline'],
              }),
              ImportRow(ImportKind.event, 'evt-review', {
                'title': 'Design review',
                'projectId': 'proj-core',
                'startsAt': pStart.toUtc().toIso8601String(),
                'endsAt': pEnd.toUtc().toIso8601String(),
              }),
            ],
          ),
        );
      });

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(
            Brightness.dark,
            ThemePalette.graphiteSilver,
          ).copyWith(platform: TargetPlatform.windows),
          builder: (context, child) =>
              RepaintBoundary(key: reviewCaptureKey, child: child!),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    openSmartImportPreview(context, app: app, privacy: privacy),
                child: const Text('Open graphite preview'),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await tester.tap(find.text('Open graphite preview'));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 80));
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
      });

      // Verify semantic import tokens under Graphite Neutral Silver.
      final tokens = TodorbitThemeTokens.of(
        tester.element(find.text('Weekly Engineering Sprint')),
      );
      expect(
        (tokens.importProposedFill.b * 255).round(),
        greaterThan((tokens.importProposedFill.r * 255).round() + 40),
      );
      expect(
        (tokens.importExistingFill.r - tokens.importExistingFill.b).abs(),
        lessThan(0.05),
      );

      // Verify bounded search box width on 1440px desktop and prerequisite title.
      final searchRect = tester.getRect(find.byType(TextField).first);
      expect(searchRect.width, lessThanOrEqualTo(340));
      expect(find.text('After: Draft architecture outline'), findsOneWidget);
      expect(find.textContaining('No issues'), findsOneWidget);
      await captureReview(tester, 'smart-import-graphite-desktop-list');

      // Switch to Calendar (Week view) and capture Graphite Neutral Silver.
      await tester.tap(find.text('Calendar'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      expect(find.text('Existing (read-only)'), findsOneWidget);
      expect(find.text('Proposed'), findsOneWidget);
      await captureReview(
        tester,
        'smart-import-graphite-desktop-calendar-week',
      );

      // Switch to Month view and capture.
      await tester.tap(find.byTooltip('Calendar view mode'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate(
          (w) =>
              w is CheckedPopupMenuItem<CalendarMode> &&
              w.value == CalendarMode.month,
        ),
      );
      await tester.pumpAndSettle();
      await captureReview(
        tester,
        'smart-import-graphite-desktop-calendar-month',
      );

      // Switch to Day view and capture.
      await tester.tap(find.byTooltip('Calendar view mode'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate(
          (w) =>
              w is CheckedPopupMenuItem<CalendarMode> &&
              w.value == CalendarMode.day,
        ),
      );
      await tester.pumpAndSettle();
      await captureReview(tester, 'smart-import-graphite-desktop-calendar-day');

      // Verify smaller desktop window (900x700) in List view without overflow.
      await tester.tap(find.bySemanticsIdentifier('smart_import.preview.list'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(900, 700);
      await tester.pumpAndSettle();
      await captureReview(tester, 'smart-import-graphite-compact-list');

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _FakeSmartImportFiles extends SmartImportFiles {
  _FakeSmartImportFiles(this.doc);
  final ImportDocument doc;
  Future<void> Function(MethodCall)? _handler;
  bool _pending = false;

  @override
  Future<void> listen(
    Object owner,
    Future<void> Function(MethodCall) handler, {
    String? profile,
  }) async {
    _handler = handler;
  }

  @override
  void stopListening(Object owner) {
    _handler = null;
  }

  Future<void> triggerAvailable() async {
    _pending = true;
    await _handler?.call(const MethodCall('available'));
  }

  @override
  Future<Object?> take() async => _pending ? 'fake.todorbit' : null;

  @override
  Future<void> acknowledge() async {
    _pending = false;
  }

  @override
  Future<ImportDocument> read(Object delivery) async => doc;
}
