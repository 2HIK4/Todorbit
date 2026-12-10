import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/app_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/appearance_preference_store.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/domain/appearance.dart';
import 'package:life_manager/features/settings/theme_dialog.dart';
import 'package:life_manager/features/shared/app_theme_tokens.dart';

void main() {
  testWidgets(
    'palette reset selects Silver and preserves density and presets',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final controller = AppController(LifeRepository(database));
      final savedPalette = ThemePalette.graphiteViolet;
      await controller.saveCustomization(
        ThemeCustomization(
          light: ThemePalette.ocean,
          dark: savedPalette,
          compact: true,
          presets: {'Saved violet': savedPalette},
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => controller)],
          child: const MaterialApp(home: Scaffold(body: ThemeDialog())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset both palettes'));
      await tester.pumpAndSettle();
      expect(controller.customization.dark, savedPalette);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      final applied = controller.customization;
      expect(applied.light, ThemePalette.light);
      expect(applied.dark, ThemePalette.graphiteSilver);
      expect(applied.compact, isTrue);
      expect(applied.presets['Saved violet'], savedPalette);
    },
  );

  test('separate palettes and theme mode survive restart', () async {
    final directory = await Directory.systemTemp.createTemp('todopilot-theme-');
    addTearDown(() => directory.delete(recursive: true));
    final store = AppearancePreferenceStore(
      File('${directory.path}/appearance.json'),
    );
    await store.save(ThemeModePreference.dark);
    final customization = ThemeCustomization(
      light: ThemePalette.light.withColor('accent', const Color(0xFF123456)),
      dark: ThemePalette.dark.withColor('accent', const Color(0xFFABCDEF)),
      calendarDefaultView: 'month',
      reducedMotion: true,
    );
    await store.saveCustomization(customization);
    expect(await store.load(), ThemeModePreference.dark);
    final reloaded = await store.loadCustomization();
    expect(reloaded.light.toJson()['accent'], '#123456');
    expect(reloaded.dark.toJson()['accent'], '#ABCDEF');
    expect(reloaded.widgetOpacity, 100);
    expect(reloaded.calendarDefaultView, 'month');
    expect(reloaded.reducedMotion, isTrue);
    await store.saveCustomization(reloaded.copyWith(widgetOpacity: 35));
    expect((await store.loadCustomization()).widgetOpacity, 35);
    await store.save(ThemeModePreference.light);
    expect(
      (await store.loadCustomization()).dark.toJson()['accent'],
      '#ABCDEF',
    );
  });

  test('the stored Beta 27 dark palette retains its explicit colors', () {
    const prior = ThemeCustomization(
      dark: ThemePalette.beta27Dark,
      compact: true,
    );
    final restored = ThemeCustomization.fromJson(prior.toJson());
    expect(restored.dark.toJson(), ThemePalette.beta27Dark.toJson());
    expect(restored.dark.toJson(), isNot(ThemePalette.dark.toJson()));
    expect(restored.compact, isTrue);
  });

  test('built-in dark choices keep text and controls readable on surfaces', () {
    expect(const ThemeCustomization().dark, ThemePalette.dark);
    expect(
      ThemePalette.darkPresets['Graphite Neutral Silver'],
      ThemePalette.dark,
    );
    expect(ThemePalette.dark['accent'], const Color(0xFFC8CDD2));
    final violet = ThemePalette.darkPresets['Graphite Violet']!;
    expect(violet['accent'], const Color(0xFFB4ABEE));
    final stored = ThemeCustomization(dark: violet, compact: true);
    final restored = ThemeCustomization.fromJson(stored.toJson());
    expect(restored.dark.toJson(), violet.toJson());
    expect(restored.compact, isTrue);
    for (final entry in ThemePalette.darkPresets.entries) {
      final palette = entry.value;
      for (final background in ['background', 'surface']) {
        for (final foreground in [
          'primaryText',
          'secondaryText',
          'accent',
          'warning',
          'error',
        ]) {
          expect(
            palette.contrast(foreground, background),
            greaterThanOrEqualTo(4.5),
            reason: '${entry.key}: $foreground on $background',
          );
        }
      }
      final label = palette['primaryText'].computeLuminance();
      final selection = Color.lerp(
        palette['surface'],
        palette['accent'],
        .24,
      )!.computeLuminance();
      expect(
        (label + .05) / (selection + .05),
        greaterThanOrEqualTo(4.5),
        reason: '${entry.key}: selected label',
      );
    }
  });

  test('theme import rejects malformed and unsupported content', () {
    final value = const ThemeCustomization().toJson();
    expect(
      ThemeCustomization.fromJson(jsonDecode(jsonEncode(value))).light.toJson(),
      ThemePalette.light.toJson(),
    );
    expect(
      () => ThemeCustomization.fromJson({...value, 'version': 2}),
      throwsFormatException,
    );
    final light = {...ThemePalette.light.toJson(), 'accent': 'javascript:bad'};
    expect(
      () => ThemeCustomization.fromJson({...value, 'light': light}),
      throwsFormatException,
    );
    expect(
      () => ThemeCustomization.fromJson({
        ...value,
        'calendarDefaultView': 'decade',
      }),
      throwsFormatException,
    );
  });

  test(
    'task panel width is device-local and keeps existing appearance',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'todorbit-panel-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/appearance.json');
      final store = AppearancePreferenceStore(file);
      expect(await store.loadTaskPanelWidth(), isNull);
      await Future.wait([
        store.save(ThemeModePreference.dark),
        store.saveCustomization(const ThemeCustomization(sidebarWidth: 260)),
        store.saveTaskPanelWidth(470),
      ]);

      final reopened = AppearancePreferenceStore(file);
      expect(await reopened.loadTaskPanelWidth(), 470);
      expect(await reopened.load(), ThemeModePreference.dark);
      expect((await reopened.loadCustomization()).sidebarWidth, 260);
      final json =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      expect(json['customization'], isNot(contains('taskPanelWidth')));
      await file.writeAsString(jsonEncode({...json, 'taskPanelWidth': -1}));
      expect(
        await AppearancePreferenceStore(file).loadTaskPanelWidth(),
        isNull,
      );
    },
  );

  test('contrast calculation warns for low contrast', () {
    final bad = ThemePalette.light.withColor(
      'primaryText',
      ThemePalette.light['surface'],
    );
    expect(bad.contrast('primaryText', 'surface'), closeTo(1, 0.01));
    expect(
      ThemePalette.light.contrast('primaryText', 'surface'),
      greaterThan(4.5),
    );
  });

  testWidgets(
    'ThemeDialog fits compact viewport with keyboard inset and uses file picker callbacks',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final tempDir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('todorbit-theme-ui-'),
      ))!;
      addTearDown(() => tester.runAsync(() => tempDir.delete(recursive: true)));
      final exportFile = File('${tempDir.path}/exported-theme.json');
      final importFile = File('${tempDir.path}/imported-theme.json');
      await tester.runAsync(
        () => importFile.writeAsString(
          jsonEncode(const ThemeCustomization(compact: true).toJson()),
        ),
      );
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final controller = AppController(LifeRepository(database));
      var importCalled = false;
      var exportCalled = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => controller)],
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 640),
                viewInsets: EdgeInsets.only(bottom: 200),
              ),
              child: Scaffold(
                resizeToAvoidBottomInset: false,
                body: ThemeDialog(
                  chooseImport: () async {
                    importCalled = true;
                    return importFile;
                  },
                  chooseExport: () async {
                    exportCalled = true;
                    return exportFile;
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Save changes').hitTestable(), findsOneWidget);

      await tester.ensureVisible(find.byType(Scrollable).first);
      await tester.scrollUntilVisible(
        find.text('Export JSON'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Export JSON'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      expect(exportCalled, isTrue);
      expect(await tester.runAsync(() => exportFile.exists()), isTrue);

      await tester.ensureVisible(find.text('Import JSON'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import JSON'));
      for (
        var i = 0;
        i < 10 && find.textContaining('Theme imported').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(importCalled, isTrue);
      expect(find.textContaining('Theme imported'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  test('info token orders after border, defaults legacy themes, and drives import tokens', () {
    final borderIdx = ThemePalette.keys.indexOf('border');
    final infoIdx = ThemePalette.keys.indexOf('info');
    final successIdx = ThemePalette.keys.indexOf('success');
    expect(infoIdx, borderIdx + 1);
    expect(successIdx, infoIdx + 1);

    final fullJson = const ThemeCustomization().toJson();
    final legacyLight = Map<String, dynamic>.from(fullJson['light'] as Map)
      ..remove('info');
    final legacyDark = Map<String, dynamic>.from(fullJson['dark'] as Map)
      ..remove('info');
    final legacyPreset = Map<String, dynamic>.from(legacyLight);
    final legacyTheme = {
      ...fullJson,
      'light': legacyLight,
      'dark': legacyDark,
      'presets': {'Legacy Light': legacyPreset},
    };

    final restored = ThemeCustomization.fromJson(legacyTheme);
    expect(restored.light['info'], ThemePalette.light['info']);
    expect(restored.dark['info'], ThemePalette.dark['info']);
    expect(
      restored.presets['Legacy Light']!['info'],
      ThemePalette.light['info'],
    );

    final customPalette = ThemePalette.light.withColor(
      'info',
      const Color(0xFF7C3AED),
    );
    final customTokens = TodorbitThemeTokens.fromPalette(
      Brightness.light,
      customPalette,
    );
    expect(customTokens.importProposedAccent, const Color(0xFF7C3AED));
    expect(
      customTokens.importProposedFill,
      isNot(TodorbitThemeTokens.light().importProposedFill),
    );
  });

  testWidgets(
    'Customize Theme shows Information between Border and Success and clips scroll above footer',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final controller = AppController(LifeRepository(database));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => controller)],
          child: const MaterialApp(home: Scaffold(body: ThemeDialog())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Border'),
        50,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final borderY = tester.getTopLeft(find.text('Border')).dy;
      final infoY = tester.getTopLeft(find.text('Information')).dy;
      final successY = tester.getTopLeft(find.text('Success')).dy;
      expect(infoY, greaterThan(borderY));
      expect(successY, greaterThan(infoY));

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('theme-info-preview-card')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final previewRect = tester.getRect(
        find.byKey(const ValueKey('theme-info-preview-card')),
      );
      final saveRect = tester.getRect(find.text('Save changes'));
      final clipRect = tester.getRect(find.byType(ClipRect).first);
      expect(previewRect.bottom, lessThanOrEqualTo(clipRect.bottom + 0.1));
      expect(previewRect.bottom, lessThan(saveRect.top));
      expect(find.text('Customize Theme'), findsOneWidget);
      expect(find.text('Cancel').hitTestable(), findsOneWidget);
      expect(find.text('Save changes').hitTestable(), findsOneWidget);
    },
  );
}
