import 'features/smart_import/smart_import_host.dart';
import 'platform/smart_import_files.dart';
import 'data/alarm_device_store.dart';
import 'features/shared/app_restart_scope.dart';
import 'features/shared/app_motion.dart';
import 'features/shared/unsaved_editor_guard.dart';
import 'features/shared/pointer_cancellation_scope.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'features/shared/week_start_localizations.dart';
import 'features/shared/app_theme.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app/app_controller.dart';
import 'app/sync_controller.dart';
import 'app/sync_runtime.dart';
import 'app/private_acceptance_probe.dart';
import 'app/sync_background.dart';
import 'app/privacy_manager.dart';
import 'data/app_database.dart';
import 'data/widget_configuration_store.dart';
import 'data/appearance_preference_store.dart';
import 'data/calendar_preference_store.dart';
import 'data/backup_service.dart';
import 'data/life_repository.dart';
import 'data/migration_gate.dart';
import 'data/privacy_store.dart';
import 'data/profile_paths.dart';
import 'data/private_test_environment.dart';
import 'data/cloud/google_drive_auth.dart';
import 'app/update_controller.dart';
import 'app/update_runtime.dart';
import 'data/build_identity.dart';
import 'features/settings/update_panel.dart';
import 'platform/windows_update_install.dart';
import 'domain/appearance.dart';
import 'domain/models.dart';
import 'features/workspace/workspace.dart';
import 'features/settings/privacy_dialog.dart';
import 'features/settings/settings_transfer.dart';
import 'features/startup/startup_page.dart';
import 'features/widget/desktop_widget.dart';
import 'features/widget/native_widget_service.dart';
import 'domain/widget_configuration.dart';
import 'features/mobile/mobile_workspace.dart';
import 'platform/android/android_surfaces.dart';
import 'platform/android/android_platform.dart';

Future<void> main(List<String> args) => _startApplication(args);

@pragma('vm:entry-point')
Future<void> androidSyncBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  var retry = false;
  try {
    if (BuildIdentity.isDev) return;
    final root = await AndroidPlatform.channel.invokeMethod<String>('dataRoot');
    if (root == null) return;
    ProfilePaths.configureAndroidRoot(root);
    retry = await runBackgroundSync(publish: publishAndroidRepository);
  } catch (_) {
    // The durable queue/backoff is retained; authentication or lock attention
    // is presented only in the foreground.
  } finally {
    await AndroidPlatform.channel.invokeMethod<void>('backgroundComplete', {
      'retry': retry,
    });
  }
}

/// Bounded JobScheduler entry point. UI owns restores and schema upgrades.
@pragma('vm:entry-point')
Future<void> androidBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppDatabase? database;
  try {
    final root = await AndroidPlatform.channel.invokeMethod<String>('dataRoot');
    if (root == null) return;
    ProfilePaths.configureAndroidRoot(root);
    final file = AppDatabase.fileInDataRoot(root);
    if (!await file.exists() ||
        await MigrationGate.olderSchema(file) != null ||
        await BackupService(file).hasScheduledRestore() ||
        await BackupService(file).restoreAwaitingOpen()) {
      return;
    }
    final privacy = await (await PrivacyStore.openDefault()).load();
    database = await AppDatabase.openDefault();
    final repository = LifeRepository(database);
    final today = DateTime.now();
    await repository.ensureRecurringTasks(
      localDate(today),
      localDate(DateTime(today.year, today.month, today.day + 90)),
    );
    await publishAndroidRepository(repository, privacy);
  } catch (_) {
    debugPrint(
      'Background reminders could not refresh. Open Todorbit to review.',
    );
  } finally {
    await database?.close();
    await AndroidPlatform.channel.invokeMethod<void>('backgroundComplete');
  }
}

Future<void> _startApplication(
  List<String> args, {
  bool migrationApproved = false,
}) async {
  try {
    await _prepareApplication(args, migrationApproved: migrationApproved);
  } catch (failure) {
    runApp(
      MaterialApp(
        home: StartupPage(
          children: [
            const Text('Todorbit could not access its local profile.'),
            const SizedBox(height: 12),
            SelectableText('$failure'),
            const SizedBox(height: 12),
            const Text(
              'Check available storage and file access, then retry. Your data has not been reset.',
            ),
            const SizedBox(height: 16),
            _StartupRetry(arguments: args),
          ],
        ),
      ),
    );
  }
}

Future<void> _prepareApplication(
  List<String> args, {
  bool migrationApproved = false,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    final nativeDev = await WindowsUpdateInstall.channel.invokeMethod<bool>(
      'isDevBuild',
    );
    if (nativeDev != BuildIdentity.isDev) {
      throw StateError(
        'The executable and data bundle have different application identities.',
      );
    }
  }
  if (PrivateTestEnvironment.enabled) {
    PrivateTestEnvironment.validate();
    if (args.contains('--sync-background') ||
        args.contains('--legacy-flutter-widget')) {
      throw StateError('Private test builds require the foreground app.');
    }
  }
  if (Platform.isWindows && args.contains('--sync-background')) {
    try {
      await runBackgroundSync();
    } catch (_) {
      /* A bounded worker never opens error dialogs over a locked app. */
    }
    exit(0);
  }
  if (Platform.isAndroid) {
    final root = await AndroidPlatform.channel.invokeMethod<String>('dataRoot');
    if (root == null) {
      throw StateError('Android private storage is unavailable');
    }
    ProfilePaths.configureAndroidRoot(root);
  }
  final privacyStore = await PrivacyStore.openDefault();
  late final PrivacySettings privacySettings;
  try {
    privacySettings = await privacyStore.load();
    if (privacySettings.enabled && privacySettings.lockOnLaunch) {
      await privacyStore.setSession(unlocked: false);
    }
  } catch (_) {
    runApp(
      MaterialApp(
        home: StartupPage(
          children: [
            const Text(
              'Privacy settings could not be read. Restore the settings from a trusted backup before opening Todorbit.',
            ),
            const SizedBox(height: 16),
            _StartupRetry(arguments: args),
          ],
        ),
      ),
    );
    return;
  }
  final appearanceStore = await AppearancePreferenceStore.openDefault();
  final calendarPreferenceStore = await CalendarPreferenceStore.openDefault();
  final root = ProfilePaths.dataRoot();
  final freshDatabase = AppDatabase.fileInDataRoot(root);
  final legacyDatabase = ProfilePaths.legacyDatabaseIn(root);
  final offerLegacyImport =
      !ProfilePaths.usesLegacyProfileIn(root) &&
      !await freshDatabase.exists() &&
      await legacyDatabase.exists();
  final databaseFile = await AppDatabase.defaultFile();
  final backupService = BackupService(databaseFile);
  late final AppDatabase database;
  try {
    if (await backupService.pendingRestoreName() != null) {
      final companion = NativeWidgetService();
      if (companion.isAvailable) {
        await companion.close();
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      await backupService.applyScheduledRestore(
        appSchemaVersion: AppDatabase.currentSchemaVersion,
      );
    }
    final olderSchema = await MigrationGate.olderSchema(databaseFile);
    if (olderSchema != null && olderSchema > 0 && !migrationApproved) {
      runApp(_MigrationApprovalApp(arguments: args, olderSchema: olderSchema));
      return;
    }
    // A schema-0 file is not a valid managed backup. Its creation transaction
    // must validate/recover it first, without deleting or replacing the file.
    if (olderSchema != 0) {
      await backupService.ensureAutomaticBackup(
        appSchemaVersion: AppDatabase.currentSchemaVersion,
      );
    }
    database = await AppDatabase.openDefault();
    try {
      if (await backupService.restoreAwaitingOpen()) {
        await LifeRepository(database).quarantineRestoredSync();
      }
    } catch (_) {
      await database.close();
      rethrow;
    }
  } catch (failure) {
    runApp(
      _StartupFailureApp(
        backupService: backupService,
        hasPendingRestore: await backupService.hasScheduledRestore(),
        arguments: args,
        failure: '$failure',
      ),
    );
    return;
  }
  final privacy = PrivacyManager(privacyStore, privacySettings);
  if (await backupService.restoreAwaitingOpen()) {
    await LifeRepository(database).quarantineRestoredSync();
  }
  privacy.startInactivityCheck();
  final controller = AppController(
    LifeRepository(database),
    appearanceStore: appearanceStore,
    calendarPreferenceStore: calendarPreferenceStore,
    backupService: backupService,
    widgetStore: WidgetConfigurationStore(databaseFile.parent),
  );
  var controllerInitialized = false;
  try {
    await controller.initialize();
    controllerInitialized = true;
    final restoredSettings = await backupService.restoredPortableSettings();
    if (restoredSettings != null) {
      final transfer = SettingsTransfer.decode(restoredSettings);
      await transfer.applyTo(controller, transfer.categories.keys.toSet());
      // Do not open the app with a replayable personalization receipt. If
      // finalization fails, startup stops before the user can make new edits.
      await backupService.markRestoreOpened();
    }
  } catch (failure) {
    controller.dispose();
    await database.close();
    privacy.dispose();
    runApp(
      _StartupFailureApp(
        backupService: backupService,
        hasPendingRestore: await backupService.hasScheduledRestore(),
        arguments: args,
        failure: controllerInitialized
            ? 'Database opened, but restored personalization could not be finalized: $failure'
            : 'Database or profile settings could not be loaded: $failure',
        databaseOpened: controllerInitialized,
      ),
    );
    return;
  }
  try {
    await backupService.markRestoreOpened();
  } catch (_) {
    // A status receipt must never block access to a verified database.
  }
  if (Platform.isWindows && !PrivateTestEnvironment.enabled) {
    final companion = NativeWidgetService();
    if (companion.isAvailable && kReleaseMode) {
      try {
        await companion.synchronizeStartup();
      } catch (failure) {
        debugPrint('Could not synchronize widget startup: $failure');
      }
      try {
        await companion.restoreEnabledWidgets();
      } catch (failure) {
        debugPrint('Could not restore enabled widgets: $failure');
      }
    }
    if (companion.isAvailable &&
        ((await controller.repository.notificationSettings()).enabled ||
            await controller.repository.hasEventReminders() ||
            await controller.repository.hasTaskReminders(
              includeAlarms: await AlarmDeviceStore.active().enabled(),
            ))) {
      try {
        await companion.ensureRemindersRunning();
      } catch (failure) {
        debugPrint('Could not start reminder companion: $failure');
      }
    }
  }
  final taskArgument = args.indexOf('--task-id');
  if (PrivateTestEnvironment.enabled) {
    final root = PrivateTestEnvironment.validate();
    var nativeProbe = false;
    if (args.contains('--private-store-probe')) {
      final store = SecureCloudTokenStore(
        databaseFile.absolute.path,
        purpose: 'oauth-client',
      );
      if (await store.read() != null) {
        throw StateError('Probe requires an unused private store.');
      }
      await store.write('synthetic-private-profile-probe');
      if (await store.read() != 'synthetic-private-profile-probe') {
        throw StateError('Private credential round trip failed.');
      }
      await store.delete();
      if (await store.read() != null) {
        throw StateError('Private credential cleanup failed.');
      }
      nativeProbe = true;
    }
    await File('${root.path}/runtime-paths.json').writeAsString(
      jsonEncode({
        'privateDriveTest': true,
        'appdata': Platform.environment['APPDATA'],
        'localAppdata': Platform.environment['LOCALAPPDATA'],
        'database': databaseFile.absolute.path,
        'credentialDirectory':
            '${databaseFile.parent.path}${Platform.pathSeparator}private-credentials',
        'executable': Platform.resolvedExecutable,
        'nativeCredentialProbePassed': nativeProbe,
        'nativeCompanionEnabled': false,
        'updaterEnabled': false,
        'observedAt': DateTime.now().toUtc().toIso8601String(),
      }),
    );
  }
  if (taskArgument >= 0 && taskArgument + 1 < args.length) {
    controller.select(args[taskArgument + 1]);
  }
  final legacyWidgetMode =
      Platform.isWindows && args.contains('--legacy-flutter-widget');
  final sync =
      !BuildIdentity.isDev && (Platform.isWindows || Platform.isAndroid)
      ? createSyncRuntime(controller, privacy)
      : null;
  if (sync != null) {
    if (PrivateTestEnvironment.enabled &&
        (args.contains('--private-cloud-preflight') ||
            args.contains('--private-sync-now'))) {
      await sync.initialize();
      await runPrivateAcceptanceProbe(args, sync);
    } else {
      unawaited(sync.initialize());
    }
  }
  var restarting = false;
  final editorNavigation = EditorNavigationController();
  Future<void> checkUpdateExit() async {
    if (backupService.snapshotInProgress ||
        await backupService.hasScheduledRestore() ||
        await backupService.restoreAwaitingOpen()) {
      throw StateError(
        'Finish the backup or restore before installing the update.',
      );
    }
    if (restarting || controller.activeTimer != null || privacy.locked) {
      throw StateError(
        'Finish the active session before installing the update.',
      );
    }
    if (editorNavigation.isAttached) {
      throw StateError('Finish editing before installing the update.');
    }
  }

  Future<void> beforeUpdateExit(
    Future<void> Function() authorize,
    Future<VoidCallback> Function() reserveInput,
  ) => finishWindowsUpdateHandoff(
    fence: backupService.withUpdateExitFence,
    checkExit: checkUpdateExit,
    closeCompanion: () async {
      final companion = NativeWidgetService();
      if (companion.isAvailable) await companion.close();
    },
    reserveInput: reserveInput,
    closeProfile: () async {
      restarting = true;
      await sync?.shutdown();
      await privacy.shutdown();
      await database.close();
    },
    authorize: authorize,
    showRecovery: () {
      runApp(
        const MaterialApp(
          home: StartupPage(
            children: [
              Text('The update could not finish.'),
              Text('Close and reopen Todorbit to continue.'),
            ],
          ),
        ),
      );
    },
  );

  Future<void> restartAfterRestore() async {
    if (restarting) return;
    restarting = true;
    try {
      // Drain exchanges and privacy writes before detaching their consumers.
      if (kDebugMode) {
        debugPrint('Restore restart: draining Sync');
      }
      await sync?.shutdown();
      if (kDebugMode) {
        debugPrint('Restore restart: closing privacy session');
      }
      await privacy.shutdown();
      final companion = NativeWidgetService();
      if (companion.isAvailable) await companion.close();
      runApp(
        const MaterialApp(
          home: StartupPage(
            children: [Text('Applying backup and restarting Todorbit...')],
          ),
        ),
      );
      // Unmount the old providers, timers and platform observers before closing
      // SQLite. Startup then performs its existing verified replacement,
      // Before Restore, privacy, migration and Sync quarantine checks.
      if (kDebugMode) {
        debugPrint('Restore restart: detaching profile UI');
      }
      await WidgetsBinding.instance.endOfFrame;
      if (kDebugMode) {
        debugPrint('Restore restart: closing database');
      }
      await database.close();
      if (kDebugMode) {
        debugPrint('Restore restart: guarded startup');
      }
      await _startApplication(args);
      if (kDebugMode) {
        debugPrint('Restore restart: complete');
      }
    } catch (_) {
      runApp(
        const MaterialApp(
          home: StartupPage(
            children: [
              Text('Automatic restart could not finish.'),
              Text(
                'Close and reopen Todorbit to continue. Your backup and restore recovery files are retained.',
              ),
            ],
          ),
        ),
      );
    }
  }

  runApp(
    AppRestartScope(
      restart: restartAfterRestore,
      child: ProviderScope(
        overrides: [
          appControllerProvider.overrideWith((ref) => controller),
          privacyManagerProvider.overrideWith((ref) => privacy),
          syncControllerProvider.overrideWith((ref) => sync),
        ],
        child: legacyWidgetMode && !privacy.enabled
            ? DesktopWidgetApp(
                diagnostics: args.contains('--widget-diagnostics'),
                onExit: () async {
                  await database.close();
                  exit(0);
                },
              )
            : LifeManagerApp(
                databaseFile: databaseFile,
                editorNavigation: editorNavigation,
                checkUpdateExit: checkUpdateExit,
                beforeUpdateExit: beforeUpdateExit,
                appearanceFile: appearanceStore.file,
                openAppearance: args.contains('--appearance'),
                initialNavigation:
                    args.contains('--navigate') &&
                        args.indexOf('--navigate') + 1 < args.length
                    ? args[args.indexOf('--navigate') + 1]
                    : null,
                editWidget: args.contains('--edit-widget')
                    ? (args.contains('calendar')
                          ? DesktopWidgetKind.calendar
                          : DesktopWidgetKind.tasks)
                    : null,
                legacyImportFile: offerLegacyImport ? legacyDatabase : null,
                mobileLayout: kDebugMode && args.contains('--mobile-preview'),
              ),
      ),
    ),
  );
}

class _MigrationApprovalApp extends StatefulWidget {
  const _MigrationApprovalApp({
    required this.arguments,
    required this.olderSchema,
  });
  final List<String> arguments;
  final int olderSchema;

  @override
  State<_MigrationApprovalApp> createState() => _MigrationApprovalAppState();
}

class _MigrationApprovalAppState extends State<_MigrationApprovalApp> {
  bool busy = false;

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: StartupPage(
      children: [
        const Icon(Icons.storage_outlined, size: 40),
        const SizedBox(height: 16),
        const Text('Database upgrade required'),
        const SizedBox(height: 12),
        Text(
          'This database uses schema ${widget.olderSchema}. Todorbit will create and verify a Before upgrade backup, then migrate it to schema ${AppDatabase.currentSchemaVersion}. If backup or migration fails, the workspace will not open. Your data will not be reset.',
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy
              ? null
              : () async {
                  if (busy) return;
                  setState(() => busy = true);
                  await _startApplication(
                    widget.arguments,
                    migrationApproved: true,
                  );
                },
          child: const Text('Back up and upgrade database'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: busy ? null : () => exit(0),
          child: const Text('Exit without changes'),
        ),
      ],
    ),
  );
}

class _StartupFailureApp extends StatefulWidget {
  const _StartupFailureApp({
    required this.backupService,
    required this.hasPendingRestore,
    required this.arguments,
    required this.failure,
    this.databaseOpened = false,
  });
  final BackupService backupService;
  final bool hasPendingRestore;
  final List<String> arguments;
  final String failure;
  final bool databaseOpened;

  @override
  State<_StartupFailureApp> createState() => _StartupFailureAppState();
}

class _StartupFailureAppState extends State<_StartupFailureApp> {
  bool busy = false;
  String? error;

  Future<void> _retry() async {
    if (busy) return;
    setState(() => busy = true);
    await _startApplication(widget.arguments);
  }

  Future<void> _cancelRestore() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.backupService.cancelScheduledRestore();
      await main(widget.arguments);
    } catch (failure) {
      if (mounted) {
        setState(() {
          error = '$failure';
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: StartupPage(
      children: [
        Text(
          widget.databaseOpened
              ? 'The database opened, but restored personalization could not be applied. The main app was not started. Your Before Restore database and settings recovery files remain available.'
              : 'Todorbit could not prepare its database. The main app was not started. Review the error below before retrying.',
        ),
        const SizedBox(height: 12),
        SelectableText(widget.failure),
        const SizedBox(height: 12),
        const Text(
          'Check disk space and file access. For a damaged database or settings file, preserve the profile and recover a known-good copy before retrying.',
        ),
        const SizedBox(height: 8),
        SelectableText('Database: ${widget.backupService.databaseFile.path}'),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: busy ? null : _retry,
          child: const Text('Retry opening Todorbit'),
        ),
        if (widget.hasPendingRestore)
          OutlinedButton(
            onPressed: busy ? null : _cancelRestore,
            child: const Text(
              'Cancel scheduled restore and retry current database',
            ),
          ),
        if (error != null) Text(error!),
      ],
    ),
  );
}

class _StartupRetry extends StatefulWidget {
  const _StartupRetry({required this.arguments});
  final List<String> arguments;
  @override
  State<_StartupRetry> createState() => _StartupRetryState();
}

class _StartupRetryState extends State<_StartupRetry> {
  bool busy = false;
  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy
        ? null
        : () async {
            if (busy) return;
            setState(() => busy = true);
            await _startApplication(widget.arguments);
          },
    child: const Text('Retry opening Todorbit'),
  );
}

class LifeManagerApp extends ConsumerStatefulWidget {
  const LifeManagerApp({
    super.key,
    this.databaseFile,
    this.appearanceFile,
    this.openAppearance = false,
    this.editWidget,
    this.initialNavigation,
    this.legacyImportFile,
    this.mobileLayout = false,
    this.editorNavigation,
    this.checkUpdateExit,
    this.beforeUpdateExit,
  });

  final File? databaseFile;
  final File? appearanceFile;
  final bool openAppearance;
  final DesktopWidgetKind? editWidget;
  final String? initialNavigation;
  final File? legacyImportFile;
  final bool mobileLayout;
  final EditorNavigationController? editorNavigation;
  final Future<void> Function()? checkUpdateExit;
  final Future<void> Function(
    Future<void> Function() authorize,
    Future<VoidCallback> Function() reserveInput,
  )?
  beforeUpdateExit;

  @override
  ConsumerState<LifeManagerApp> createState() => _LifeManagerAppState();
}

class _LifeManagerAppState extends ConsumerState<LifeManagerApp>
    with WidgetsBindingObserver {
  StreamSubscription<FileSystemEvent>? _databaseChanges;
  Timer? _refreshDebounce;
  Timer? _backupTimer;
  bool _databaseRefreshPending = false;
  bool _appearanceRefreshPending = false;
  String? _lastCaptionTheme;
  AndroidSurfaceCoordinator? _androidSurfaces;
  UpdateController? _updates;
  final _navigator = GlobalKey<NavigatorState>();
  final _smartImportRoutes = RouteObserver<ModalRoute<dynamic>>();

  void _syncCaptionTheme(ThemeData theme) {
    if (!Platform.isWindows) return;
    String rgb(Color color) => color
        .toARGB32()
        .toRadixString(16)
        .padLeft(8, '0')
        .substring(2)
        .toUpperCase();
    final values = [
      theme.brightness == Brightness.dark ? 'dark' : 'light',
      rgb(theme.colorScheme.surface),
      rgb(theme.colorScheme.onSurface),
    ];
    final signature = values.join('/');
    if (_lastCaptionTheme == signature) return;
    _lastCaptionTheme = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await const MethodChannel('life_manager/window_theme')
            .invokeMethod<void>('set', values);
      } on MissingPluginException {
        _lastCaptionTheme = null;
      } on PlatformException {
        _lastCaptionTheme = null;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.beforeUpdateExit != null) {
        unawaited(_startUpdates());
      }
    });
    if (Platform.isAndroid) {
      _androidSurfaces = AndroidSurfaceCoordinator(
        ref.read(appControllerProvider),
        ref.read(privacyManagerProvider),
      );
    }
    if (ref.read(appControllerProvider).backupService != null) {
      _backupTimer = Timer.periodic(const Duration(hours: 6), (_) {
        ref.read(appControllerProvider).checkAutomaticBackup();
      });
    }
    final file = widget.databaseFile;
    if (Platform.isWindows && file != null) {
      _databaseChanges = file.parent.watch().listen((event) {
        final changed = event.path.toLowerCase();
        final databaseChanged = changed.startsWith(file.path.toLowerCase());
        final appearanceChanged =
            widget.appearanceFile != null &&
            changed == widget.appearanceFile!.path.toLowerCase();
        if (!databaseChanged && !appearanceChanged) return;
        _databaseRefreshPending |= databaseChanged;
        _appearanceRefreshPending |= appearanceChanged;
        _refreshDebounce?.cancel();
        _refreshDebounce = Timer(const Duration(milliseconds: 250), () {
          if (!mounted) return;
          final controller = ref.read(appControllerProvider);
          final refreshDatabase = _databaseRefreshPending;
          final refreshAppearance = _appearanceRefreshPending;
          _databaseRefreshPending = false;
          _appearanceRefreshPending = false;
          if (refreshDatabase) controller.refresh();
          if (refreshAppearance) controller.reloadTheme();
        });
      });
    }
  }

  Future<void> _startUpdates() async {
    try {
      final updates = await openUpdateRuntime(
        checkWindowsExit: widget.checkUpdateExit!,
        beforeWindowsExit: (authorize) =>
            widget.beforeUpdateExit!(authorize, _reserveUpdateInput),
      );
      if (!mounted) {
        updates?.dispose();
        return;
      }
      setState(() => _updates = updates);
      await updates?.start();
    } catch (error) {
      debugPrint('Could not initialize software updates: $error');
    }
  }

  bool _updateInputReserved = false;
  bool _handlingUpdateExit = false;

  Future<VoidCallback> _reserveUpdateInput() async {
    final navigator = _navigator.currentState;
    if (navigator == null) throw StateError('Todorbit is closing.');
    final route = DialogRoute<void>(
      context: navigator.context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(content: Text('Preparing to install the update…')),
      ),
    );
    void release() {
      _updateInputReserved = false;
      if (route.isActive) navigator.removeRoute(route);
    }

    _updateInputReserved = true;
    try {
      unawaited(navigator.push(route));
      await WidgetsBinding.instance.endOfFrame.timeout(
        const Duration(seconds: 3),
      );
    } catch (_) {
      release();
      rethrow;
    }
    return release;
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    if (_updateInputReserved || _handlingUpdateExit) {
      return AppExitResponse.cancel;
    }
    final updates = _updates;
    if (Platform.isWindows &&
        updates != null &&
        updates.preferences?.automaticDownloads == true &&
        updates.canInstallOnExit &&
        _navigator.currentState?.canPop() == false &&
        ref.read(appControllerProvider).activeTimer == null &&
        !ref.read(privacyManagerProvider).locked) {
      _handlingUpdateExit = true;
      try {
        final editor = widget.editorNavigation;
        if (editor?.isAttached != true) {
          await updates.install(restart: false);
          if (!mounted ||
              ref.read(appControllerProvider).activeTimer != null ||
              ref
                      .read(appControllerProvider)
                      .backupService
                      ?.snapshotInProgress ==
                  true) {
            return AppExitResponse.cancel;
          }
        }
        // Preflight can yield long enough for an editor to open.
        if (editor?.isAttached == true && !await editor!.confirmLeave()) {
          return AppExitResponse.cancel;
        }
      } finally {
        _handlingUpdateExit = false;
      }
    }
    return AppExitResponse.exit;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final privacy = ref.read(privacyManagerProvider);
    if (state == AppLifecycleState.resumed) {
      _updates?.resume();
      unawaited(privacy.resumed());
      ref.read(syncControllerProvider)?.setForeground(true);
      ref.read(appControllerProvider).refresh();
      ref.read(appControllerProvider).checkAutomaticBackup();
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      ref.read(syncControllerProvider)?.setForeground(false);
      privacy.becameInactive();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updates?.dispose();
    _refreshDebounce?.cancel();
    _backupTimer?.cancel();
    _databaseChanges?.cancel();
    _androidSurfaces?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final preference = ref.watch(appControllerProvider.select((c) => c.theme));
    final firstWeekday = ref.watch(
      appControllerProvider.select((c) => c.firstWeekday),
    );
    final customization = ref.watch(
      appControllerProvider.select((c) => c.customization),
    );
    final privacy = ref.watch(privacyManagerProvider);
    final mode = switch (preference) {
      ThemeModePreference.light => ThemeMode.light,
      ThemeModePreference.dark => ThemeMode.dark,
      ThemeModePreference.system => ThemeMode.system,
    };
    final home = privacy.locked && !Platform.isAndroid
        ? const LockScreen()
        : Listener(
            onPointerDown: (_) => privacy.activity(),
            child: Focus(
              onKeyEvent: (_, _) {
                privacy.activity();
                return KeyEventResult.ignored;
              },
              child: Platform.isAndroid || widget.mobileLayout
                  ? MobileWorkspace(locked: privacy.locked)
                  : Workspace(
                      openAppearance: widget.openAppearance,
                      editWidget: widget.editWidget,
                      initialNavigation: widget.initialNavigation,
                      legacyImportFile: widget.legacyImportFile,
                      editorNavigation: widget.editorNavigation,
                    ),
            ),
          );
    final importAvailable =
        smartImportEnabled && (Platform.isWindows || Platform.isAndroid);
    return MaterialApp(
      supportedLocales: Platform.isAndroid || widget.mobileLayout
          ? const [
              Locale('en'),
              Locale('ar'),
              Locale('he'),
              Locale('fa'),
              Locale('ur'),
              Locale('fr'),
              Locale('de'),
              Locale('es'),
              Locale('ru'),
              Locale('ja'),
              Locale('zh'),
              Locale('ko'),
              Locale('hi'),
              Locale('tr'),
              Locale('pt'),
              Locale('it'),
            ]
          : const [Locale('en')],
      localizationsDelegates: [
        if (!Platform.isAndroid && !widget.mobileLayout)
          WeekStartLocalizationsDelegate(firstWeekday),
        if (Platform.isAndroid || widget.mobileLayout)
          ...GlobalMaterialLocalizations.delegates,
      ],
      themeAnimationDuration:
          customization.reducedMotion ||
              WidgetsBinding
                  .instance
                  .platformDispatcher
                  .accessibilityFeatures
                  .disableAnimations
          ? Duration.zero
          : AppMotion.duration,
      navigatorKey: _navigator,
      title: BuildIdentity.name,
      debugShowCheckedModeBanner: false,
      themeMode: mode,
      theme: _theme(Brightness.light, customization.light),
      darkTheme: _theme(Brightness.dark, customization.dark),
      builder: (context, child) {
        _syncCaptionTheme(Theme.of(context));
        child = UpdateScope(
          notifier: _updates,
          child: child ?? const SizedBox.shrink(),
        );
        final existing = MediaQuery.of(context);
        final systemScale = existing.textScaler.scale(16) / 16;
        final preferenceScale = customization.textScale;
        if (widget.mobileLayout && !Platform.isAndroid) {
          return Center(
            child: SizedBox(
              width: 390,
              child: MediaQuery(
                data: existing.copyWith(
                  size: Size(390, existing.size.height),
                  textScaler: TextScaler.linear(systemScale * preferenceScale),
                  disableAnimations:
                      customization.reducedMotion || existing.disableAnimations,
                ),
                child: AppMotionTheme(
                  child: PointerCancellationScope(child: child),
                ),
              ),
            ),
          );
        }
        return MediaQuery(
          data: existing.copyWith(
            textScaler: TextScaler.linear(systemScale * preferenceScale),
            disableAnimations:
                ref.read(appControllerProvider).customization.reducedMotion ||
                existing.disableAnimations,
          ),
          child: AppMotionTheme(
            child: PointerCancellationScope(
              child: Platform.isAndroid
                  ? Stack(
                      children: [
                        ExcludeSemantics(
                          excluding: privacy.locked,
                          child: AbsorbPointer(
                            absorbing: privacy.locked,
                            child: child,
                          ),
                        ),
                        if (privacy.locked)
                          const Positioned.fill(
                            child: PopScope(canPop: false, child: LockScreen()),
                          ),
                      ],
                    )
                  : child,
            ),
          ),
        );
      },
      navigatorObservers: [if (importAvailable) _smartImportRoutes],
      home: importAvailable
          ? SmartImportHost(
              key: ObjectKey(ref.read(appControllerProvider)),
              app: ref.read(appControllerProvider),
              privacy: privacy,
              routes: _smartImportRoutes,
              child: home,
            )
          : home,
    );
  }

  ThemeData _theme(Brightness brightness, ThemePalette palette) =>
      buildAppTheme(
        brightness,
        palette,
        android: Platform.isAndroid,
        compact: ref.read(appControllerProvider).customization.compact,
      );
}
