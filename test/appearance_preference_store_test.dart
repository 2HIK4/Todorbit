import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:life_manager/app/app_controller.dart';
import 'package:life_manager/app/sync_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/appearance_preference_store.dart';
import 'package:life_manager/data/backup_service.dart';
import 'package:life_manager/data/calendar_preference_store.dart';
import 'package:life_manager/data/cloud/cloud_storage_provider.dart';
import 'package:life_manager/data/cloud/google_drive_auth.dart';
import 'package:life_manager/data/cloud/sync_engine.dart';
import 'package:life_manager/data/cloud/sync_pairing_service.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/domain/appearance.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/domain/task_view_preferences.dart';

import 'cloud/cloud_test_fakes.dart';
import 'support/mock_sync_drive.dart';

class _TestAuth extends GoogleDriveAuth {
  _TestAuth()
    : super(
        client: MockClient((_) async => throw StateError('No network')),
        store: MemoryTokenStore(),
        flow: TestGoogleFlow(),
        clientId: 'fixture',
      ) {
    account = const CloudAccount('mock-only', 'tester@example.com');
  }
  @override
  Future<void> load() async {}
  @override
  Future<void> connect() async {}
}

void main() {
  test(
    'past-event expansion survives reopening an older settings file',
    () async {
      final folder = await Directory.systemTemp.createTemp(
        'todorbit-past-events-',
      );
      addTearDown(() => folder.delete(recursive: true));
      final file = File('${folder.path}/appearance-settings.json');
      await file.writeAsString('{"firstWeekday": 1}');
      final store = AppearancePreferenceStore(file);
      expect(await store.loadPastEventsExpanded(), isFalse);
      await store.savePastEventsExpanded(true);
      expect(
        await AppearancePreferenceStore(file).loadPastEventsExpanded(),
        isTrue,
      );
      expect(await AppearancePreferenceStore(file).loadFirstWeekday(), 1);
    },
  );

  test(
    'headless preference projection preserves local metadata and widget layout',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'todorbit-sync-preferences-',
      );
      final database = AppDatabase(NativeDatabase.memory());
      final appearance = AppearancePreferenceStore(
        File('${root.path}/appearance.json'),
      );
      final calendar = CalendarPreferenceStore(
        File('${root.path}/calendar.json'),
      );
      final repository = LifeRepository(database);
      final controller = AppController(
        repository,
        appearanceStore: appearance,
        calendarPreferenceStore: calendar,
      );
      try {
        await appearance.saveCustomization(
          ThemeCustomization(
            author: 'Local author',
            authorProfile: Uri.parse('https://example.com/local'),
            sidebarWidth: 300,
            openingScreen: 'inbox',
            widgetOpacity: 72,
          ),
        );
        await appearance.saveLastCalendarMode('month');
        await repository.savePortablePreferences({
          'theme': 'dark',
          'customization': const ThemeCustomization(
            textScale: 1.2,
            sidebarWidth: 200,
            openingScreen: 'today',
            widgetOpacity: 20,
          ).toJson(),
          'calendarContent': 'tasksOnly',
          'lastCalendarMode': null,
        });
        await controller.applyPortablePreferences();
        expect(await appearance.load(), ThemeModePreference.dark);
        expect(await calendar.load(), CalendarContent.tasksOnly);
        expect(await appearance.loadLastCalendarMode(), isNull);
        final projected = await appearance.loadCustomization();
        expect(projected.textScale, 1.2);
        expect(projected.author, 'Local author');
        expect(projected.authorProfile.toString(), 'https://example.com/local');
        expect(projected.sidebarWidth, 300);
        expect(projected.openingScreen, 'inbox');
        expect(projected.widgetOpacity, 72);
        final wire =
            (await repository.portablePreferences())['customization'] as Map;
        expect(wire.keys, isNot(contains('author')));
        expect(wire.keys, isNot(contains('sidebarWidth')));
        expect(wire.keys, isNot(contains('widgetOpacity')));
      } finally {
        controller.dispose();
        await database.close();
        await root.delete(recursive: true);
      }
    },
  );
  test('appearance persists and synchronizes between process stores', () async {
    final directory = await Directory.systemTemp.createTemp(
      'life-manager-appearance-test-',
    );
    final file = File(
      '${directory.path}${Platform.pathSeparator}appearance.json',
    );
    final firstDatabase = AppDatabase(NativeDatabase.memory());
    final first = AppController(
      LifeRepository(firstDatabase),
      appearanceStore: AppearancePreferenceStore(file),
    );
    try {
      await first.initialize();
      await first.setTheme(ThemeModePreference.dark);
      final secondProcessStore = AppearancePreferenceStore(file);
      expect(await secondProcessStore.load(), ThemeModePreference.dark);

      await secondProcessStore.save(ThemeModePreference.light);
      await first.reloadTheme();
      expect(first.theme, ThemeModePreference.light);
      expect(
        await AppearancePreferenceStore(file).load(),
        ThemeModePreference.light,
      );
      expect(
        first.taskViewPreferences.newTaskPlannedDay,
        NewTaskPlannedDay.today,
      );
      await first.setTaskViewPreferences(
        const TaskViewPreferences(
          newTaskPlannedDay: NewTaskPlannedDay.noDate,
          keepCompletedVisible: true,
          compositionTextDisplay: CompositionTextDisplay.full,
        ),
      );
      final persisted = await secondProcessStore.loadTaskViewPreferences();
      expect(persisted.newTaskPlannedDay, NewTaskPlannedDay.noDate);
      expect(persisted.keepCompletedVisible, isTrue);
      expect(persisted.compositionTextDisplay, CompositionTextDisplay.full);
      expect(await secondProcessStore.load(), ThemeModePreference.light);
    } finally {
      await firstDatabase.close();
      await directory.delete(recursive: true);
    }
  });

  test('fresh profile does not emit default portable preference roots when joining an existing customized workspace', () async {
    final root = await Directory.systemTemp.createTemp('todorbit-pref-join-');
    final drive = MockSyncDrive();
    final db1 = AppDatabase(NativeDatabase(File('${root.path}/dev1.sqlite')));
    final db2 = AppDatabase(NativeDatabase(File('${root.path}/dev2.sqlite')));
    final app1 = AppController(
      LifeRepository(db1),
      appearanceStore: AppearancePreferenceStore(
        File('${root.path}/dev1-appearance.json'),
      ),
      calendarPreferenceStore: CalendarPreferenceStore(
        File('${root.path}/dev1-calendar.json'),
      ),
    );
    final app2 = AppController(
      LifeRepository(db2),
      appearanceStore: AppearancePreferenceStore(
        File('${root.path}/dev2-appearance.json'),
      ),
      calendarPreferenceStore: CalendarPreferenceStore(
        File('${root.path}/dev2-calendar.json'),
      ),
    );
    final auth1 = _TestAuth(), auth2 = _TestAuth();
    late SyncController sync1, sync2;
    sync1 = SyncController(
      repository: app1.repository,
      recovery: BackupService(File('${root.path}/dev1.sqlite')),
      auth: auth1,
      storage: drive,
      pairing: SyncPairingService(storage: drive, vault: MemoryTokenStore()),
      isUnlocked: () => true,
      onApplied: () => app1.applyPortablePreferences(),
    );
    sync2 = SyncController(
      repository: app2.repository,
      recovery: BackupService(File('${root.path}/dev2.sqlite')),
      auth: auth2,
      storage: drive,
      pairing: SyncPairingService(storage: drive, vault: MemoryTokenStore()),
      isUnlocked: () => true,
      onApplied: () => app2.applyPortablePreferences(),
    );
    try {
      // Device 1 intentionally customizes theme and accent before pairing.
      await app1.initialize();
      await app1.setTheme(ThemeModePreference.dark);
      await app1.saveCustomization(
        ThemeCustomization(
          light: ThemePalette.light.withColor(
            'accent',
            const Color(0xFF6D56BD),
          ),
        ),
      );
      await app1.setFirstWeekday(1);
      await sync1.syncNow(manual: true);
      expect(sync1.status.phase, SyncPhase.upToDate);

      // Device 2 starts as a completely fresh untouched profile.
      await app2.initialize();
      expect(await app2.repository.portablePreferences(), isEmpty);

      await sync2.syncNow(manual: true);
      expect(sync2.status.conflicts, 0);
      expect(sync2.status.phase, SyncPhase.upToDate);
      expect(app2.theme, ThemeModePreference.dark);
      expect(app2.firstWeekday, 1);
      expect(app2.customization.light['accent'], const Color(0xFF6D56BD));
    } finally {
      await sync1.shutdown();
      await sync2.shutdown();
      sync1.dispose();
      sync2.dispose();
      auth1.client.close();
      auth2.client.close();
      app1.dispose();
      app2.dispose();
      await db1.close();
      await db2.close();
      await root.delete(recursive: true);
    }
  });

  test('intentional local customization before joining still preserves conflict detection against cloud customization', () async {
    final root = await Directory.systemTemp.createTemp(
      'todorbit-pref-conflict-',
    );
    final drive = MockSyncDrive();
    final db1 = AppDatabase(NativeDatabase(File('${root.path}/dev1.sqlite')));
    final db2 = AppDatabase(NativeDatabase(File('${root.path}/dev2.sqlite')));
    final app1 = AppController(
      LifeRepository(db1),
      appearanceStore: AppearancePreferenceStore(
        File('${root.path}/dev1-appearance.json'),
      ),
    );
    final app2 = AppController(
      LifeRepository(db2),
      appearanceStore: AppearancePreferenceStore(
        File('${root.path}/dev2-appearance.json'),
      ),
    );
    final auth1 = _TestAuth(), auth2 = _TestAuth();
    final sync1 = SyncController(
      repository: app1.repository,
      recovery: BackupService(File('${root.path}/dev1.sqlite')),
      auth: auth1,
      storage: drive,
      pairing: SyncPairingService(storage: drive, vault: MemoryTokenStore()),
      isUnlocked: () => true,
      onApplied: () => app1.applyPortablePreferences(),
    );
    final sync2 = SyncController(
      repository: app2.repository,
      recovery: BackupService(File('${root.path}/dev2.sqlite')),
      auth: auth2,
      storage: drive,
      pairing: SyncPairingService(storage: drive, vault: MemoryTokenStore()),
      isUnlocked: () => true,
      onApplied: () => app2.applyPortablePreferences(),
    );
    try {
      await app1.initialize();
      await app1.saveCustomization(
        ThemeCustomization(
          light: ThemePalette.light.withColor(
            'accent',
            const Color(0xFF6D56BD),
          ),
        ),
      );
      await sync1.syncNow(manual: true);

      // Device 2 intentionally picks a different accent before pairing.
      await app2.initialize();
      await app2.saveCustomization(
        ThemeCustomization(
          light: ThemePalette.light.withColor(
            'accent',
            const Color(0xFF006E82),
          ),
        ),
      );
      await sync2.syncNow(manual: true);

      expect(sync2.status.conflicts, 1);
      expect(sync2.status.phase, SyncPhase.needsAttention);
      // Intentional local choice is preserved while unresolved.
      expect(app2.customization.light['accent'], const Color(0xFF006E82));
    } finally {
      await sync1.shutdown();
      await sync2.shutdown();
      sync1.dispose();
      sync2.dispose();
      auth1.client.close();
      auth2.client.close();
      app1.dispose();
      app2.dispose();
      await db1.close();
      await db2.close();
      await root.delete(recursive: true);
    }
  });

  test('upgraded profile with pre-existing customized JSON seeds only customized keys and preserves untouched defaults', () async {
    final root = await Directory.systemTemp.createTemp(
      'todorbit-pref-upgrade-',
    );
    final db = AppDatabase(NativeDatabase.memory());
    final appearance = AppearancePreferenceStore(
      File('${root.path}/appearance.json'),
    );
    final calendar = CalendarPreferenceStore(
      File('${root.path}/calendar.json'),
    );
    await appearance.save(ThemeModePreference.dark);
    await appearance.saveFirstWeekday(1);
    await calendar.save(CalendarContent.eventsOnly);
    final app = AppController(
      LifeRepository(db),
      appearanceStore: appearance,
      calendarPreferenceStore: calendar,
    );
    try {
      await app.initialize();
      final seeded = await app.repository.portablePreferences();
      expect(seeded, {
        'theme': 'dark',
        'firstWeekday': 1,
        'calendarContent': 'eventsOnly',
      });
    } finally {
      app.dispose();
      await db.close();
      await root.delete(recursive: true);
    }
  });
}
