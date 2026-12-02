import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:life_manager/app/sync_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/backup_service.dart';
import 'package:life_manager/data/cloud/cloud_storage_provider.dart';
import 'package:life_manager/data/cloud/google_drive_auth.dart';
import 'package:life_manager/data/cloud/sync_engine.dart';
import 'package:life_manager/data/cloud/sync_pairing_service.dart';
import 'package:life_manager/data/cloud/sync_problem.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/data/sync_exchange_models.dart';
import 'package:life_manager/domain/sync/causal_record.dart';
import 'package:life_manager/features/settings/sync_settings_page.dart';

import 'cloud/cloud_test_fakes.dart';
import 'support/mock_sync_drive.dart';

class _TestableSyncController extends SyncController {
  _TestableSyncController({
    required super.repository,
    required super.recovery,
    required super.auth,
    required super.storage,
    required super.pairing,
    required super.isUnlocked,
    required super.onApplied,
  });

  void notifyChanged() => notifyListeners();
}

class _ConnectedAuth extends GoogleDriveAuth {
  _ConnectedAuth(MockClient client)
    : super(
        client: client,
        store: MemoryTokenStore(),
        flow: TestGoogleFlow(),
        clientId: 'fixture',
      ) {
    account = const CloudAccount('mock-only', 'tester@example.com');
  }

  @override
  Future<void> load() async {}

  @override
  Future<void> connect() async {
    account = const CloudAccount('mock-only', 'tester@example.com');
    needsReconnect = false;
  }
}

class _DamagedSession extends GoogleDriveAuth {
  _DamagedSession(MockClient client)
    : super(
        client: client,
        store: MemoryTokenStore(),
        flow: TestGoogleFlow(),
        clientId: 'fixture',
      );
  int loads = 0, connects = 0;
  @override
  Future<void> load() async {
    loads++;
    needsReconnect = true;
    throw const CloudFailure('Synthetic damaged saved session');
  }

  @override
  Future<void> connect() async {
    connects++;
    account = const CloudAccount('mock-only', 'Synthetic account');
    needsReconnect = false;
  }
}

void main() {
  test('a damaged saved session preserves SQL status and permits explicit reconnect', () async {
    final root = await Directory.systemTemp.createTemp('todorbit-sync-auth-');
    final database = AppDatabase(NativeDatabase.memory());
    final client = MockClient(
      (_) async => throw StateError('No real account access'),
    );
    final auth = _DamagedSession(client);
    final drive = MockSyncDrive();
    final controller = SyncController(
      repository: LifeRepository(database),
      recovery: BackupService(File('${root.path}/unused.sqlite')),
      auth: auth,
      storage: drive,
      pairing: SyncPairingService(storage: drive, vault: MemoryTokenStore()),
      isUnlocked: () => true,
      onApplied: () async {},
    );
    try {
      await controller.initialize();
      expect(controller.snapshot, isNotNull);
      expect(controller.label, 'Reconnect Google Drive');
      await controller.connect();
      expect(auth.loads, 1);
      expect(auth.connects, 1);
      expect(auth.account?.id, 'mock-only');
      expect(controller.message, isNull);
      expect(drive.uploads, 0);
    } finally {
      await controller.shutdown();
      controller.dispose();
      client.close();
      await database.close();
      await root.delete(recursive: true);
    }
  });
  test(
    'decision draft survives restart and rejects stale reviews and candidates',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'todorbit-decision-draft-',
      );
      final db = AppDatabase(NativeDatabase.memory());
      final client = MockClient(
        (_) async => throw StateError('No real network'),
      );
      final drive = MockSyncDrive();
      SyncController create() => SyncController(
        repository: LifeRepository(db),
        recovery: BackupService(File('${root.path}/unused.sqlite')),
        auth: GoogleDriveAuth(
          client: client,
          store: MemoryTokenStore(),
          flow: TestGoogleFlow(),
          clientId: 'fixture',
          enabled: false,
        ),
        storage: drive,
        pairing: SyncPairingService(storage: drive, vault: MemoryTokenStore()),
        isUnlocked: () => true,
        onApplied: () async {},
      );
      SyncConflictReview review(String token, Set<String> heads) =>
          SyncConflictReview(
            token: token,
            attentionToken: 'attention',
            reason: null,
            records: [
              SyncConflictRecord(
                entity: 'tasks',
                key: 'fixture',
                local: const {'title': 'Never persist this value'},
                review: SyncRecordReview(
                  heads: {'local', ...heads},
                  merged: const {},
                  conflicts: const [],
                ),
                candidates: const {},
                remoteHeads: heads,
              ),
            ],
          );
      final first = create(), second = create();
      try {
        final current = review('snapshot', {'remote'});
        final id = current.records.single.id;
        final older = first.saveDecisionDraft(current, {
          id: const SyncResolutionChoice.local(),
        });
        final newest = first.saveDecisionDraft(current, {
          id: const SyncResolutionChoice.revision('remote'),
        });
        await Future.wait([older, newest]);
        expect(
          (await second.loadDecisionDraft(current))[id]!.revision,
          'remote',
        );
        expect(
          await second.loadDecisionDraft(review('changed', {'remote'})),
          isEmpty,
        );
        expect(
          await second.loadDecisionDraft(
            review('snapshot', {'different-head'}),
          ),
          isEmpty,
        );
        expect(
          await File('${root.path}/sync-decision-draft.json').readAsString(),
          isNot(contains('Never persist')),
        );
        await second.saveDecisionDraft(current, const {});
        expect(await first.loadDecisionDraft(current), isEmpty);
      } finally {
        await first.shutdown();
        await second.shutdown();
        first.dispose();
        second.dispose();
        client.close();
        await db.close();
        await root.delete(recursive: true);
      }
    },
  );

  test('initial pairing refreshes snapshot before initial sync and handles pre/post-commit failures cleanly', () async {
    final root = await Directory.systemTemp.createTemp(
      'todorbit-pairing-ctrl-',
    );
    final file = File('${root.path}/planner.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    final client = MockClient((_) async => throw StateError('No real network'));
    final drive = MockSyncDrive();
    final auth = _ConnectedAuth(client);
    final controller = SyncController(
      repository: LifeRepository(db),
      recovery: BackupService(file),
      auth: auth,
      storage: drive,
      pairing: SyncPairingService(storage: drive, vault: MemoryTokenStore()),
      isUnlocked: () => true,
      onApplied: () async {},
    );
    final enteredPairing = Completer<void>();
    final releasePairing = Completer<void>();
    final enteredInitialSync = Completer<void>();
    final releaseInitialSync = Completer<void>();
    var listsSeen = 0;
    drive.beforeList = () async {
      listsSeen++;
      if (listsSeen == 1) {
        if (!enteredPairing.isCompleted) enteredPairing.complete();
        await releasePairing.future;
      } else if (listsSeen == 2) {
        drive.beforeList = null;
        if (!enteredInitialSync.isCompleted) enteredInitialSync.complete();
        await releaseInitialSync.future;
      }
    };
    try {
      await controller.initialize();
      expect(controller.snapshot?.binding, isNull);
      expect(controller.label, 'Ready to set up sync');

      final setupFuture = controller.syncNow(manual: true);
      await enteredPairing.future.timeout(const Duration(seconds: 10));
      expect(controller.busy, isTrue);
      expect(controller.pairingInProgress, isTrue);
      expect(controller.snapshot?.binding, isNull);

      releasePairing.complete();
      await enteredInitialSync.future.timeout(const Duration(seconds: 10));
      // Once activateSyncCapture commits, pairingInProgress must be false and
      // snapshot.binding must already be populated before initial sync finishes.
      expect(controller.pairingInProgress, isFalse);
      expect(
        controller.snapshot?.binding,
        isNotNull,
        reason: 'snapshot stayed stale during initial sync',
      );
      expect(controller.status.phase, SyncPhase.syncing);
      expect(controller.snapshot?.lastSuccess, isNull);

      releaseInitialSync.complete();
      await setupFuture;
      expect(controller.busy, isFalse);
      expect(controller.pairingInProgress, isFalse);
      expect(controller.snapshot?.binding, isNotNull);
      expect(controller.status.phase, SyncPhase.upToDate);
      expect(controller.status.lastSuccess, isNotNull);
    } finally {
      if (!releasePairing.isCompleted) releasePairing.complete();
      if (!releaseInitialSync.isCompleted) releaseInitialSync.complete();
      await controller.shutdown();
      controller.dispose();
      client.close();
      await db.close();
      await root.delete(recursive: true);
    }
  });

  test('failure before pairing commit stays unpaired; failure after commit keeps paired state', () async {
    final root = await Directory.systemTemp.createTemp(
      'todorbit-pairing-fail-',
    );
    final file = File('${root.path}/planner.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    final client = MockClient((_) async => throw StateError('No real network'));
    final drive = MockSyncDrive();
    final auth = _ConnectedAuth(client);
    final controller = SyncController(
      repository: LifeRepository(db),
      recovery: BackupService(file),
      auth: auth,
      storage: drive,
      pairing: SyncPairingService(storage: drive, vault: MemoryTokenStore()),
      isUnlocked: () => true,
      onApplied: () async {},
    );
    try {
      await controller.initialize();
      drive.beforeList = () async => throw const CloudFailure(
        'Offline pre-pair',
        kind: CloudFailureKind.offline,
      );
      await controller.syncNow(manual: true);
      expect(controller.busy, isFalse);
      expect(controller.pairingInProgress, isFalse);
      expect(controller.snapshot?.binding, isNull);
      expect(controller.problem?.label, 'Offline');

      // Succeed pairing, then fail initial exchange network download.
      var listsSeen = 0;
      drive.beforeList = () async {
        listsSeen++;
        if (listsSeen == 2) {
          throw const CloudFailure(
            'Offline initial sync',
            kind: CloudFailureKind.offline,
          );
        }
      };
      await controller.syncNow(manual: true);
      expect(controller.busy, isFalse);
      expect(controller.pairingInProgress, isFalse);
      expect(controller.snapshot?.binding, isNotNull);
      expect(controller.status.phase, SyncPhase.offline);

      // Retry completes cleanly.
      drive.beforeList = null;
      await controller.syncNow(manual: true);
      expect(controller.status.phase, SyncPhase.upToDate);
    } finally {
      await controller.shutdown();
      controller.dispose();
      client.close();
      await db.close();
      await root.delete(recursive: true);
    }
  });

  group('SyncSettingsPage pairing and sync status states', () {
    late Directory root;
    late AppDatabase db;
    late MockClient client;
    late _TestableSyncController controller;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('todorbit-pairing-ui-');
      db = AppDatabase(NativeDatabase.memory());
      client = MockClient((_) async => throw StateError('No real network'));
      final drive = MockSyncDrive();
      final auth = _ConnectedAuth(client);
      controller = _TestableSyncController(
        repository: LifeRepository(db),
        recovery: BackupService(File('${root.path}/unused.sqlite')),
        auth: auth,
        storage: drive,
        pairing: SyncPairingService(storage: drive, vault: MemoryTokenStore()),
        isUnlocked: () => true,
        onApplied: () async {},
      );
      controller.snapshot = await controller.repository.syncExchangeStatus();
    });

    tearDown(() async {
      await controller.shutdown();
      client.close();
      await db.close();
      if (await root.exists()) await root.delete(recursive: true);
    });

    testWidgets(
      'distinguishes connected, pairing, paired initial sync, completed, pending, conflict, and failure states',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [syncControllerProvider.overrideWith((_) => controller)],
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(child: SyncSettingsPage()),
              ),
            ),
          ),
        );
        await tester.pump();

        // 1. Google account connected (unpaired).
        expect(find.text('Ready to set up sync'), findsOneWidget);
        expect(find.text('Standard Sync ready'), findsOneWidget);
        expect(find.text('Set up sync'), findsOneWidget);

        // 2. Workspace pairing in progress.
        controller.busy = true;
        controller.pairingInProgress = true;
        controller.notifyChanged();
        await tester.pump();
        expect(find.text('Setting up sync'), findsOneWidget);
        expect(find.text('Standard Sync ready'), findsNothing);

        // 3. Workspace paired & Initial synchronization in progress.
        controller.pairingInProgress = false;
        controller.standardSync = true;
        controller.snapshot = const SyncExchangeStatus(
          binding: SyncBinding(
            workspace: '32a0b8fc-9474-46cf-b40e-c0d2399a110c',
            account: 'mock-only',
            device: '628318fd-baf1-4462-9c10-a3ea5a918001',
          ),
          enabled: true,
          automatic: true,
          quarantined: false,
          pending: 0,
          conflicts: 0,
          waiting: 0,
          changeToken: null,
          lastSuccess: null,
          retryAt: null,
          errorCode: null,
        );
        controller.engine.status = const SyncEngineStatus(SyncPhase.syncing);
        controller.notifyChanged();
        await tester.pump();
        expect(find.text('Initial sync in progress'), findsOneWidget);
        expect(find.text('Standard Sync ready'), findsNothing);
        expect(find.text('Set up sync'), findsNothing);
        expect(find.text('Set up Private Encrypted Sync'), findsNothing);
        expect(find.text('No successful sync yet'), findsOneWidget);
        expect(find.text('Sync now'), findsOneWidget);

        // 4. Synchronization completed.
        controller.busy = false;
        controller.engine.status = SyncEngineStatus(
          SyncPhase.upToDate,
          lastSuccess: DateTime.utc(2026, 12, 1, 18, 0),
        );
        controller.notifyChanged();
        await tester.pump();
        expect(find.text('Up to date'), findsOneWidget);
        expect(find.textContaining('Last successful sync'), findsOneWidget);
        expect(find.text('Pending changes: 0'), findsOneWidget);

        // 5. Pending work (including waiting groups count).
        controller.engine.status = const SyncEngineStatus(
          SyncPhase.pending,
          pending: 3,
          waiting: 2,
        );
        controller.notifyChanged();
        await tester.pump();
        expect(find.text('Changes pending'), findsOneWidget);
        expect(find.text('Pending changes: 3'), findsOneWidget);
        expect(find.text('Waiting to apply: 2'), findsOneWidget);

        // Waiting count clears once continuation finishes even if snapshot is older.
        controller.engine.status = const SyncEngineStatus(
          SyncPhase.pending,
          pending: 1,
          waiting: 0,
        );
        controller.notifyChanged();
        await tester.pump();
        expect(find.text('Waiting to apply: 2'), findsNothing);
        expect(find.text('Waiting to apply: 0'), findsNothing);

        // 6. Conflicts.
        controller.engine.status = const SyncEngineStatus(
          SyncPhase.needsAttention,
          conflicts: 2,
        );
        controller.notifyChanged();
        await tester.pump();
        expect(find.text('Conflict needs review'), findsOneWidget);
        expect(find.text('2 conflicts need attention'), findsOneWidget);
        expect(find.text('Review conflicts'), findsOneWidget);

        // 7. Failure.
        controller.engine.status = SyncEngineStatus(
          SyncPhase.offline,
          problem: SyncProblem.from(
            const CloudFailure('Offline', kind: CloudFailureKind.offline),
          ),
        );
        controller.notifyChanged();
        await tester.pump();
        expect(find.text('Offline'), findsOneWidget);
        expect(find.text("You're offline"), findsOneWidget);
        expect(find.text('Retry sync'), findsOneWidget);
      },
    );
  });
}
