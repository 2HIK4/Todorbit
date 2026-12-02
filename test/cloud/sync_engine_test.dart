import 'dart:io';

import '../support/mock_sync_drive.dart';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/backup_service.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/data/sync_exchange_models.dart';
import 'package:life_manager/data/cloud/cloud_storage_provider.dart';
import 'package:life_manager/data/cloud/sync_engine.dart';
import 'package:life_manager/data/cloud/sync_batch_codec.dart';
import 'package:life_manager/domain/appearance.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/domain/sync/portable_preferences.dart';

class _ScheduledEngine extends SyncEngine {
  _ScheduledEngine({
    required super.repository,
    required super.storage,
    required super.recovery,
    required super.loadKey,
    required super.now,
  }) : super(isUnlocked: () => true, verifyWorkspace: (_, _) async {});
  int attempts = 0;
  @override
  Future<void> syncNow({bool manual = false, bool localOnly = false}) async {
    attempts++;
  }
}

void main() {
  late Directory root;
  late AppDatabase left, right;
  late LifeRepository sender, receiver;
  late BackupService leftRecovery, rightRecovery;
  late SyncEngine a, b;
  late MockSyncDrive drive;
  const first = SyncBinding(
    workspace: '32a0b8fc-9474-46cf-b40e-c0d2399a110c',
    account: 'mock-only',
    device: '628318fd-baf1-4462-9c10-a3ea5a918001',
  );
  const second = SyncBinding(
    workspace: '32a0b8fc-9474-46cf-b40e-c0d2399a110c',
    account: 'mock-only',
    device: '628318fd-baf1-4462-9c10-a3ea5a918002',
  );
  var unlocked = true;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('todorbit-engine-mock-');
    final l = File('${root.path}/left.sqlite'),
        r = File('${root.path}/right.sqlite');
    left = AppDatabase(
      NativeDatabase.createInBackground(
        l,
        setup: (db) {
          db.execute('PRAGMA busy_timeout = 5000');
          db.execute('PRAGMA foreign_keys = ON');
          db.execute('PRAGMA journal_mode = WAL');
        },
      ),
    );
    right = AppDatabase(
      NativeDatabase.createInBackground(
        r,
        setup: (db) {
          db.execute('PRAGMA busy_timeout = 5000');
          db.execute('PRAGMA foreign_keys = ON');
          db.execute('PRAGMA journal_mode = WAL');
        },
      ),
    );
    sender = LifeRepository(left);
    receiver = LifeRepository(right);
    leftRecovery = BackupService(l);
    rightRecovery = BackupService(r);
    await sender.addTask(const TaskDraft(title: 'Synthetic local task'));
    await sender.activateSyncCapture(
      workspaceId: first.workspace,
      accountId: first.account,
      deviceId: first.device,
      recovery: leftRecovery,
    );
    await receiver.activateSyncCapture(
      workspaceId: second.workspace,
      accountId: second.account,
      deviceId: second.device,
      recovery: rightRecovery,
    );
    drive = MockSyncDrive();
    unlocked = true;
    final key = SyncWorkspaceKey.generate();
    a = SyncEngine(
      repository: sender,
      storage: drive,
      recovery: leftRecovery,
      loadKey: (_) async => key,
      isUnlocked: () => unlocked,
      verifyWorkspace: (_, _) async {},
    );
    b = SyncEngine(
      repository: receiver,
      storage: drive,
      recovery: rightRecovery,
      loadKey: (_) async => key,
      isUnlocked: () => unlocked,
      verifyWorkspace: (_, _) async {},
    );
  });
  tearDown(() async {
    await a.close();
    await b.close();
    await left.close();
    await right.close();
    await root.delete(recursive: true);
  });
  test(
    'bounded shared exchange converges and duplicate clicks share one job',
    () async {
      final one = a.syncNow(manual: true), two = a.syncNow(manual: true);
      expect(identical(one, two), isTrue);
      await one;
      await b.syncNow(manual: true);
      expect((await receiver.tasks()).single.title, 'Synthetic local task');
      expect(b.status.phase, SyncPhase.upToDate);
      final downloads = drive.downloads;
      await b.syncNow(manual: true);
      expect(drive.downloads, downloads);
      expect((await receiver.tasks()), hasLength(1));
    },
  );
  test(
    'a manual request joining a skipped automatic check still exchanges data',
    () async {
      final automatic = a.syncNow();
      final manual = a.syncNow(manual: true);
      expect(identical(automatic, manual), isTrue);
      await manual;
      expect(drive.uploads, greaterThan(0));
      expect(a.status.phase, SyncPhase.upToDate);
      expect((await sender.syncExchangeStatus()).pending, 0);
    },
  );

  testWidgets(
    'startup, active polling, debounced edits and throttled resume release timers on close',
    (tester) async {
      var clock = DateTime.utc(2026, 11, 3);
      final scheduled = _ScheduledEngine(
        repository: sender,
        storage: drive,
        recovery: leftRecovery,
        loadKey: a.loadKey,
        now: () => clock,
      );
      scheduled.start();
      scheduled.start();
      expect(scheduled.attempts, 1);
      scheduled.localChanged();
      scheduled.localChanged();
      await tester.pump(const Duration(milliseconds: 749));
      expect(scheduled.attempts, 1);
      await tester.pump(const Duration(milliseconds: 1));
      expect(scheduled.attempts, 2);
      await tester.pump(const Duration(minutes: 2));
      expect(scheduled.attempts, 3);
      scheduled.setForeground(false);
      scheduled.localChanged();
      await tester.pump(const Duration(minutes: 4));
      expect(scheduled.attempts, 3);
      scheduled.setForeground(true);
      expect(scheduled.attempts, 4);
      scheduled.setForeground(false);
      scheduled.setForeground(true);
      expect(scheduled.attempts, 4);
      clock = clock.add(const Duration(seconds: 16));
      scheduled.setForeground(false);
      scheduled.setForeground(true);
      expect(scheduled.attempts, 5);
      await scheduled.close();
      await tester.pump(const Duration(minutes: 4));
      expect(scheduled.attempts, 5);
    },
  );

  test('encrypted exchange retires a superseded multi-record conflict without a decision', () async {
    await a.syncNow(manual: true);
    await b.syncNow(manual: true);
    await receiver.updateTask(
      (await receiver.tasks()).single,
      const TaskDraft(title: 'Agreed title'),
    );
    await left.transaction(() async {
      await sender.updateTask(
        (await sender.tasks()).single,
        const TaskDraft(title: 'Earlier title'),
      );
      await sender.addCategory('Retain grouped work');
    });
    await a.syncNow(manual: true);
    await b.syncNow(manual: true);
    expect(b.status.conflicts, 1);
    expect(b.status.phase, SyncPhase.needsAttention);
    await sender.updateTask(
      (await sender.tasks()).single,
      const TaskDraft(title: 'Agreed title'),
    );
    await a.syncNow(manual: true);
    await b.syncNow(manual: true);
    expect(b.status.conflicts, 0);
    expect(b.status.phase, SyncPhase.upToDate);
    expect((await receiver.syncExchangeStatus()).waiting, 0);
    expect((await receiver.categories()).single.name, 'Retain grouped work');
    expect((await receiver.tasks()).single.title, 'Agreed title');
  });

  test('metadata-only file notifications never exchange or restart a completed sync', () async {
    await sender.setAutomaticSync(first, true);
    await a.syncNow();
    final uploads = drive.uploads,
        downloads = drive.downloads,
        lists = drive.lists;
    await a.syncNow(localOnly: true);
    await a.syncNow(localOnly: true);
    expect(drive.uploads, uploads);
    expect(drive.downloads, downloads);
    expect(drive.lists, lists);
    expect(a.status.phase, SyncPhase.upToDate);
  });
  test(
    'ambiguous uploads retry exact ciphertext and cannot duplicate domain work',
    () async {
      drive.failAfterUpload = true;
      await a.syncNow(manual: true);
      expect(a.status.phase, SyncPhase.offline);
      final original = drive.payloads.values.single;
      final failed = await sender.syncExchangeStatus();
      expect(failed.pending, greaterThan(0));
      expect(failed.retryAt, isNotNull);
      await a.syncNow(manual: true);
      expect(drive.payloads.values.last, orderedEquals(original));
      await b.syncNow(manual: true);
      expect((await receiver.tasks()), hasLength(1));
      expect((await sender.syncExchangeStatus()).pending, 0);
    },
  );
  test('a failed page never advances its durable cursor; expired history rescans retained facts', () async {
    await a.syncNow(manual: true);
    drive.failDownload = true;
    await b.syncNow(manual: true);
    expect((await receiver.syncExchangeStatus()).changeToken, isNull);
    drive.failDownload = false;
    await b.syncNow(manual: true);
    expect((await receiver.tasks()), hasLength(1));
    drive.expired = true;
    await b.syncNow(manual: true);
    expect((await receiver.syncExchangeStatus()).changeToken, isNull);
    await b.syncNow(manual: true);
    expect((await receiver.tasks()), hasLength(1));
    expect((await receiver.syncExchangeStatus()).changeToken, isNotNull);
  });
  test(
    'lock, automatic opt-out and account mismatch perform no network exchange',
    () async {
      await a.syncNow();
      expect(drive.uploads, 0);
      unlocked = false;
      await a.syncNow(manual: true);
      expect(drive.uploads, 0);
      unlocked = true;
      drive.account = const CloudAccount(
        'different-account',
        'Synthetic other',
      );
      await a.syncNow(manual: true);
      expect(drive.uploads, 0);
      expect(drive.lists, 0);
      expect(a.status.phase, SyncPhase.disconnected);
    },
  );
  test('background budget yields without consuming queued bytes or adding failure backoff', () async {
    final bounded = SyncEngine(
      repository: sender,
      storage: drive,
      recovery: leftRecovery,
      loadKey: (_) async => SyncWorkspaceKey.generate(),
      isUnlocked: () => true,
      verifyWorkspace: (_, _) async {},
      timeBudget: Duration.zero,
    );
    try {
      await bounded.syncNow(manual: true);
      expect(bounded.status.phase, SyncPhase.pending);
      expect(drive.uploads, 0);
      expect((await sender.syncExchangeStatus()).retryAt, isNull);
      expect((await sender.syncExchangeStatus()).pending, greaterThan(0));
      expect(await sender.acquireSyncLease(first), isNotNull);
    } finally {
      await bounded.close();
    }
  });
  test('workspace verification failure is actionable and cannot upload queued edits', () async {
    final verified = SyncEngine(
      repository: sender,
      storage: drive,
      recovery: leftRecovery,
      loadKey: (_) async => SyncWorkspaceKey.generate(),
      isUnlocked: () => true,
      verifyWorkspace: (_, _) async =>
          throw const FormatException('Untrusted proof'),
    );
    try {
      await verified.syncNow(manual: true);
      expect(verified.status.phase, SyncPhase.needsAttention);
      expect(verified.status.notice, contains('could not be verified'));
      expect(drive.uploads, 0);
      expect((await sender.syncExchangeStatus()).pending, greaterThan(0));
    } finally {
      await verified.close();
    }
  });
  test('a changed background privacy policy fences a job before receiving remote content', () async {
    await a.syncNow(manual: true);
    var allowed = true;
    drive.beforeList = () async => allowed = false;
    final protected = SyncEngine(
      repository: receiver,
      storage: drive,
      recovery: rightRecovery,
      loadKey: (_) async => SyncWorkspaceKey.generate(),
      isUnlocked: () => true,
      canExchange: () async => allowed,
      verifyWorkspace: (_, _) async {},
    );
    try {
      await protected.syncNow(manual: true);
      expect(protected.status.phase, SyncPhase.error);
      expect(await receiver.tasks(), isEmpty);
      expect((await receiver.syncExchangeStatus()).changeToken, isNull);
      expect(drive.downloads, 0);
    } finally {
      await protected.close();
    }
  });

  test('early blocked conflict groups do not starve independent safe groups past the 128-step budget', () async {
    // Seed a shared conflicting customization key plus 6 historical devices
    // each emitting an early blocked mutation group (first_sequence = 1),
    // followed by 25 independent safe task groups (first_sequence = 2..26).
    Map<String, Object> customAccent(Color color) {
      final json = ThemeCustomization(
        light: ThemePalette.light.withColor('accent', color),
      ).toJson();
      for (final field in deviceLocalThemeFields) {
        json.remove(field);
      }
      return json;
    }

    await sender.savePortablePreference(
      'customization',
      customAccent(const Color(0xFF6D56BD)),
    );
    await a.syncNow(manual: true);

    // Receiver has a conflicting local customization value on device 'second'.
    await receiver.savePortablePreference(
      'customization',
      customAccent(const Color(0xFF006A66)),
    );

    // Add 5 more peer devices that each emit a concurrent root mutation group
    // on the conflicting key so 6 early blocked groups exist at seq = 1.
    final extraDbs = <AppDatabase>[];
    try {
      for (var d = 0; d < 5; d++) {
        final extraFile = File('${root.path}/peer-$d.sqlite');
        final extraDb = AppDatabase(NativeDatabase(extraFile));
        extraDbs.add(extraDb);
        final extraRepo = LifeRepository(extraDb);
        final extraRecovery = BackupService(extraFile);
        await extraRepo.savePortablePreference(
          'customization',
          customAccent(Color(0xFF112230 + d)),
        );
        await extraRepo.activateSyncCapture(
          workspaceId: first.workspace,
          accountId: first.account,
          deviceId: '628318fd-baf1-4462-9c10-a3ea5a91801$d',
          recovery: extraRecovery,
        );
        final extraEngine = SyncEngine(
          repository: extraRepo,
          storage: drive,
          recovery: extraRecovery,
          loadKey: a.loadKey,
          isUnlocked: () => true,
          verifyWorkspace: (_, _) async {},
        );
        // Only upload without downloading to keep first_sequence = 1.
        final batch = await extraRepo.prepareNextSyncBatch(
          SyncBinding(
            workspace: first.workspace,
            account: first.account,
            device: '628318fd-baf1-4462-9c10-a3ea5a91801$d',
          ),
          (await a.loadKey(first))!,
        );
        final uploaded = await drive.upload(
          batch!.bytes,
          batch.properties,
          (_, _, _) {},
        );
        await extraRepo.acknowledgeSyncBatch(batch, uploaded);
        await extraEngine.close();
      }

      // Sender creates 25 independent safe task groups (seq 2..26).
      for (var i = 0; i < 25; i++) {
        await sender.addTask(TaskDraft(title: 'Safe task $i'));
      }
      await a.syncNow(manual: true);

      // Single manual sync on receiver must apply ALL 26 safe tasks + 1 seed
      // task (27 total) on pass 1 instead of starving at 128 iterations.
      await b.syncNow(manual: true);
      final receivedTitles = (await receiver.tasks())
          .map((t) => t.title)
          .toSet();
      expect(receivedTitles, contains('Synthetic local task'));
      for (var i = 0; i < 25; i++) {
        expect(
          receivedTitles,
          contains('Safe task $i'),
          reason: 'Safe task $i was starved behind blocked conflict retries',
        );
      }
      expect(b.status.conflicts, 1);
      expect(b.status.waiting, 6);
      expect(b.status.phase, SyncPhase.needsAttention);

      // Resolving the conflict on receiver and restarting converges with sender.
      final resolveLease = await receiver.acquireSyncLease(second);
      expect(resolveLease, isNotNull);
      try {
        final review = (await receiver.reviewSyncConflicts(
          second,
          lease: resolveLease!,
        ))!;
        final rec = review.records.single;
        final resolved = await receiver.resolveSyncConflicts(
          second,
          lease: resolveLease,
          reviewedToken: review.token,
          choices: {rec.id: const SyncResolutionChoice.local()},
        );
        expect(resolved.state, SyncApplyState.applied);
      } finally {
        await receiver.releaseSyncLease(resolveLease!);
      }
      await b.close();
      await right.close();

      // Reopen receiver DB from disk (simulating app restart) and converge.
      final reopenedDb = AppDatabase(
        NativeDatabase.createInBackground(
          File('${root.path}/right.sqlite'),
          setup: (db) {
            db.execute('PRAGMA busy_timeout = 5000');
            db.execute('PRAGMA foreign_keys = ON');
            db.execute('PRAGMA journal_mode = WAL');
          },
        ),
      );
      extraDbs.add(reopenedDb);
      final reopenedRepo = LifeRepository(reopenedDb);
      final reopenedEngine = SyncEngine(
        repository: reopenedRepo,
        storage: drive,
        recovery: rightRecovery,
        loadKey: a.loadKey,
        isUnlocked: () => true,
        verifyWorkspace: (_, _) async {},
      );
      try {
        await reopenedEngine.syncNow(manual: true);
        await a.syncNow(manual: true);
        await reopenedEngine.syncNow(manual: true);
        expect(reopenedEngine.status.conflicts, 0);
        expect(reopenedEngine.status.phase, SyncPhase.upToDate);
        expect(a.status.conflicts, 0);
        expect(a.status.phase, SyncPhase.upToDate);
        expect((await reopenedRepo.tasks()).length, 26);
        expect((await sender.tasks()).length, 26);
      } finally {
        await reopenedEngine.close();
      }
    } finally {
      for (final db in extraDbs) {
        await db.close();
      }
    }
  });

  test('more than 128 safe groups stays bounded per cycle when automatic is off and converges on repeated manual sync', () async {
    await a.syncNow(manual: true);
    await b.syncNow(manual: true);
    for (var i = 0; i < 132; i++) {
      await sender.addTask(TaskDraft(title: 'Batch task $i'));
    }
    await a.syncNow(manual: true);

    // With automatic=false, a single manual cycle is bounded at 128 groups and
    // reports SyncPhase.pending, then a repeated manual sync finishes all 132.
    await receiver.setAutomaticSync(second, false);
    await b.syncNow(manual: true);
    final afterFirstPass = await receiver.tasks();
    expect(afterFirstPass.length, lessThan(133));
    expect(b.status.phase, SyncPhase.pending);

    await b.syncNow(manual: true);
    expect((await receiver.tasks()).length, 133);
    expect(b.status.phase, SyncPhase.upToDate);
  });

  test('automatic mode schedules continuation after bounded 128-group cycle and converges', () async {
    await a.syncNow(manual: true);
    await b.syncNow(manual: true);
    for (var i = 0; i < 132; i++) {
      await sender.addTask(TaskDraft(title: 'Auto task $i'));
    }
    await a.syncNow(manual: true);
    await receiver.setAutomaticSync(second, true);
    await b.close();
    final autoEngine = SyncEngine(
      repository: receiver,
      storage: drive,
      recovery: rightRecovery,
      loadKey: b.loadKey,
      isUnlocked: () => true,
      changeDebounce: Duration.zero,
      verifyWorkspace: (_, _) async {},
    );
    try {
      final converged = autoEngine.changes.firstWhere(
        (s) => s.phase == SyncPhase.upToDate,
      );
      await autoEngine.syncNow(manual: true);
      await converged.timeout(const Duration(seconds: 20));
      expect((await receiver.tasks()).length, 133);
      expect(autoEngine.status.phase, SyncPhase.upToDate);
      expect(autoEngine.status.waiting, 0);
    } finally {
      await autoEngine.close();
    }
  });

  test('localOnly watcher tick with zero local pending preserves armed continuation timer', () async {
    await a.syncNow(manual: true);
    await b.syncNow(manual: true);
    for (var i = 0; i < 132; i++) {
      await sender.addTask(TaskDraft(title: 'LocalOnly preserve $i'));
    }
    await a.syncNow(manual: true);
    await receiver.setAutomaticSync(second, true);

    await b.close();
    final autoEngine = SyncEngine(
      repository: receiver,
      storage: drive,
      recovery: rightRecovery,
      loadKey: b.loadKey,
      isUnlocked: () => true,
      changeDebounce: const Duration(milliseconds: 120),
      verifyWorkspace: (_, _) async {},
    );
    try {
      final converged = autoEngine.changes.firstWhere(
        (s) => s.phase == SyncPhase.upToDate,
      );
      await autoEngine.syncNow(manual: true);
      expect(autoEngine.status.phase, SyncPhase.pending);
      expect(autoEngine.status.waiting, greaterThan(0));
      // Simulate file-watcher notification right after bounded pass: must NOT
      // cancel the continuation timer scheduled for remaining groups.
      await autoEngine.syncNow(localOnly: true);
      await converged.timeout(const Duration(seconds: 20));
      expect((await receiver.tasks()).length, 133);
      expect(autoEngine.status.waiting, 0);
      expect(autoEngine.status.phase, SyncPhase.upToDate);
    } finally {
      await autoEngine.close();
    }
  });
}
