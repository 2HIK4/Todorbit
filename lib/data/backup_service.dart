import '../domain/alarms.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:meta/meta.dart' show visibleForTesting;
import 'package:path/path.dart' as path;
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:crypto/crypto.dart';

import 'widget_configuration_store.dart';
import 'profile_fingerprint.dart';
import '../domain/notifications.dart';

enum BackupKind { automatic, beforeUpgrade, beforeRestore, manual }

class BackupRecord {
  const BackupRecord({
    required this.file,
    required this.kind,
    required this.createdAt,
    required this.bytes,
    required this.schemaVersion,
  });
  final File file;
  final BackupKind kind;
  final DateTime createdAt;
  final int bytes;
  final int schemaVersion;
}

class BackupSummary {
  const BackupSummary(this.counts);
  final Map<String, int> counts;

  String get description => counts.entries
      .where((entry) => entry.value > 0)
      .map((entry) => '${entry.value} ${entry.key}')
      .join(' · ');
}

/// Creates standalone, integrity-checked SQLite snapshots through VACUUM INTO.
/// It never copies a live WAL file or removes user-created backup files.
class BackupService {
  BackupService(this.databaseFile);
  static final _restoreFences = <String>{};
  int _activeSnapshots = 0;
  bool _updateExitReserved = false;
  bool get snapshotInProgress => _activeSnapshots > 0;

  Future<T> _whileSnapshot<T>(Future<T> Function() action) async {
    if (_updateExitReserved) {
      throw StateError('Todorbit is closing to install an update.');
    }
    _activeSnapshots++;
    try {
      return await action();
    } finally {
      _activeSnapshots--;
    }
  }

  /// Share the profile's restore boundary with confirmed planner imports.
  /// Order a confirmed import entirely before or after publishing a pending
  /// restore marker. The fence also covers startup database replacement.
  Future<T> withRestoreFence<T>(Future<T> Function() action) async {
    if (_updateExitReserved) {
      throw StateError('Todorbit is closing to install an update.');
    }
    return _withRestoreFence(action);
  }

  Future<T> _withRestoreFence<T>(Future<T> Function() action) async {
    final lock = File(
      path.join(databaseFile.parent.absolute.path, 'restore-access.lock'),
    );
    final key = path.normalize(
      Platform.isWindows ? lock.path.toLowerCase() : lock.path,
    );
    if (!_restoreFences.add(key)) {
      throw StateError('A restore or import is already in progress');
    }
    RandomAccessFile? handle;
    try {
      final type = await FileSystemEntity.type(lock.path, followLinks: false);
      if (type != FileSystemEntityType.notFound &&
          type != FileSystemEntityType.file) {
        throw StateError('The profile restore lock is unavailable');
      }
      handle = await lock.open(mode: FileMode.append);
      await handle.lock(FileLock.exclusive);
      return await action();
    } finally {
      try {
        await handle?.close();
      } finally {
        _restoreFences.remove(key);
      }
    }
  }

  /// A successful handoff closes the profile. Keep new snapshots excluded
  /// while authorization is written and the process exits.
  Future<void> withUpdateExitFence(Future<void> Function() action) async {
    if (_updateExitReserved || snapshotInProgress) {
      throw StateError(
        'Finish the backup or restore before installing the update.',
      );
    }
    _updateExitReserved = true;
    try {
      await _withRestoreFence(action);
    } catch (_) {
      _updateExitReserved = false;
      rethrow;
    }
  }

  final File databaseFile;
  static const automaticRetention = 14;
  static final _managedName = RegExp(
    r'^(auto|before-upgrade|before-restore|manual)-\d{8}T\d{6}\d{6}Z\.sqlite$',
  );

  File get _restoreMarker =>
      File(path.join(databaseFile.parent.path, 'pending-restore.json'));

  File get _restoreStatus =>
      File(path.join(databaseFile.parent.path, 'restore-status.json'));

  Directory get backupDirectory =>
      Directory(path.join(databaseFile.parent.path, 'backups'));

  static final Map<String, (int mtimeMs, int size, int schema)> _schemaCache =
      {};

  @visibleForTesting
  static void clearSchemaCacheForTesting() => _schemaCache.clear();

  @visibleForTesting
  static int get schemaCacheCountForTesting => _schemaCache.length;

  Future<int> _cachedOrInspectSnapshot(String filename, FileStat stat) async {
    final cached = _schemaCache[filename];
    if (cached != null &&
        cached.$1 == stat.modified.millisecondsSinceEpoch &&
        cached.$2 == stat.size) {
      return cached.$3;
    }
    int schema;
    try {
      schema = await Isolate.run(() => _inspectSnapshot(filename));
    } catch (_) {
      schema = -1;
    }
    _schemaCache[filename] = (
      stat.modified.millisecondsSinceEpoch,
      stat.size,
      schema,
    );
    return schema;
  }

  Future<List<BackupRecord>> list() async {
    if (!await backupDirectory.exists()) return [];
    final files = await backupDirectory
        .list(followLinks: false)
        .where(
          (item) =>
              item is File && _managedName.hasMatch(path.basename(item.path)),
        )
        .cast<File>()
        .toList();
    final result = <BackupRecord>[];
    for (final file in files) {
      final name = path.basename(file.path);
      final kind = name.startsWith('auto-')
          ? BackupKind.automatic
          : name.startsWith('before-upgrade-')
          ? BackupKind.beforeUpgrade
          : name.startsWith('before-restore-')
          ? BackupKind.beforeRestore
          : BackupKind.manual;
      final stat = await file.stat();
      final schema = await _cachedOrInspectSnapshot(file.path, stat);
      result.add(
        BackupRecord(
          file: file,
          kind: kind,
          createdAt: _timeFromFilename(name),
          bytes: stat.size,
          schemaVersion: schema,
        ),
      );
    }
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  Future<bool> _hasRecentAutomaticBackup(DateTime current) async {
    if (!await backupDirectory.exists()) return false;
    final files = await backupDirectory
        .list(followLinks: false)
        .where(
          (item) =>
              item is File &&
              path.basename(item.path).startsWith('auto-') &&
              _managedName.hasMatch(path.basename(item.path)),
        )
        .cast<File>()
        .toList();
    for (final file in files) {
      final name = path.basename(file.path);
      final createdAt = _timeFromFilename(name);
      final age = current.difference(createdAt);
      if (!age.isNegative && age < const Duration(hours: 24)) {
        final stat = await file.stat();
        if (stat.size > 0) {
          final schema = await _cachedOrInspectSnapshot(file.path, stat);
          if (schema >= 0) return true;
        }
      }
    }
    return false;
  }

  Future<BackupRecord?> ensureAutomaticBackup({
    required int appSchemaVersion,
    DateTime? now,
  }) async {
    if (!await databaseFile.exists()) return null;
    final current = now?.toUtc() ?? DateTime.now().toUtc();
    final sourcePath = databaseFile.path;
    final databaseSchema = await Isolate.run(
      () => _inspectSnapshot(sourcePath),
    );
    if (databaseSchema > appSchemaVersion) {
      throw StateError(
        'Database schema $databaseSchema is newer than this app',
      );
    }
    if (databaseSchema < appSchemaVersion) {
      return createBackup(BackupKind.beforeUpgrade, now: current);
    }
    if (await _hasRecentAutomaticBackup(current)) return null;
    return createBackup(BackupKind.automatic, now: current);
  }

  Future<BackupRecord> createBackup(BackupKind kind, {DateTime? now}) =>
      _whileSnapshot(() => _createBackup(kind, now: now));

  Future<BackupRecord> _createBackup(BackupKind kind, {DateTime? now}) async {
    if (!await databaseFile.exists()) {
      throw StateError('There is no database to back up');
    }
    await backupDirectory.create(recursive: true);
    final instant = now?.toUtc() ?? DateTime.now().toUtc();
    final stamp = _stamp(instant);
    final prefix = switch (kind) {
      BackupKind.automatic => 'auto',
      BackupKind.beforeUpgrade => 'before-upgrade',
      BackupKind.beforeRestore => 'before-restore',
      BackupKind.manual => 'manual',
    };
    final destination = File(
      path.join(backupDirectory.path, '$prefix-$stamp.sqlite'),
    );
    final temporary = File('${destination.path}.tmp');
    if (await destination.exists() || await temporary.exists()) {
      throw StateError('Backup name already exists');
    }
    try {
      final sourcePath = databaseFile.path;
      final temporaryPath = temporary.path;
      final schema = await Isolate.run(
        () => _writeSnapshot(sourcePath, temporaryPath),
      );
      await Isolate.run(() => _validateLifeManagerSnapshot(temporaryPath));
      await temporary.rename(destination.path);
      if (kind == BackupKind.automatic) await _pruneAutomatic(instant);
      final stat = await destination.stat();
      return BackupRecord(
        file: destination,
        kind: kind,
        createdAt: instant,
        bytes: stat.size,
        schemaVersion: schema,
      );
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }

  /// Publishes a consistent, standalone SQLite export at a user-chosen path.
  /// An existing file is never intentionally replaced.
  Future<File> exportTo(File destination) =>
      _whileSnapshot(() => _exportTo(destination));

  Future<File> _exportTo(File destination) async {
    if (!await databaseFile.exists()) {
      throw StateError('There is no database to export');
    }
    if (path.extension(destination.path).toLowerCase() != '.sqlite') {
      throw ArgumentError('Choose a .sqlite filename');
    }
    if (!await destination.parent.exists()) {
      throw StateError('The export folder does not exist');
    }
    final temporary = File('${destination.path}.life-manager-tmp');
    if (await destination.exists() || await temporary.exists()) {
      throw StateError('The export filename already exists');
    }
    try {
      final sourcePath = databaseFile.path;
      final temporaryPath = temporary.path;
      await Isolate.run(() => _writeSnapshot(sourcePath, temporaryPath));
      await Isolate.run(() => _validateLifeManagerSnapshot(temporaryPath));
      if (await destination.exists()) {
        throw StateError('The export filename was created by another process');
      }
      await temporary.rename(destination.path);
      return destination;
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }

  /// Stages an external SQLite file as a verified managed snapshot. The live
  /// database is changed only by the reviewed next-launch restore flow.
  Future<BackupRecord> importSnapshot(
    File source, {
    required int appSchemaVersion,
  }) => _whileSnapshot(() => _importSnapshot(source, appSchemaVersion));

  Future<BackupRecord> _importSnapshot(
    File source,
    int appSchemaVersion,
  ) async {
    if (!await source.exists()) throw StateError('Import file is missing');
    await backupDirectory.create(recursive: true);
    final instant = DateTime.now().toUtc();
    final destination = File(
      path.join(backupDirectory.path, 'manual-${_stamp(instant)}.sqlite'),
    );
    final temporary = File('${destination.path}.tmp');
    if (await destination.exists() || await temporary.exists()) {
      throw StateError('An import with this timestamp already exists');
    }
    try {
      final sourcePath = source.path;
      final temporaryPath = temporary.path;
      final schema = await Isolate.run(
        () => _writeSnapshot(sourcePath, temporaryPath, includeWidgets: false),
      );
      if (schema < 1 || schema > appSchemaVersion) {
        throw StateError('Import schema $schema is unsupported');
      }
      await Isolate.run(() => _validateLifeManagerSnapshot(temporaryPath));
      if (await destination.exists()) {
        throw StateError('Import name was created by another process');
      }
      await temporary.rename(destination.path);
      final stat = await destination.stat();
      return BackupRecord(
        file: destination,
        kind: BackupKind.manual,
        createdAt: instant,
        bytes: stat.size,
        schemaVersion: schema,
      );
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }

  Future<void> _pruneAutomatic(DateTime current) async {
    final currentHistory = <BackupRecord>[];
    final futureDated = <BackupRecord>[];
    for (final item in await list()) {
      if (item.kind != BackupKind.automatic) continue;
      final history = item.createdAt.isAfter(current)
          ? futureDated
          : currentHistory;
      history.add(item);
    }
    // list() returns newest first. A corrected clock must leave room for new
    // daily snapshots even when the previous clock filled the retention limit.
    final ordered = [...currentHistory, ...futureDated];
    for (final stale in ordered.skip(automaticRetention)) {
      await stale.file.delete();
    }
  }

  Future<String?> pendingRestoreName() async {
    if (!await _restoreMarker.exists()) return null;
    final marker = jsonDecode(await _restoreMarker.readAsString()) as Map;
    return marker['filename'] as String;
  }

  Future<bool> hasScheduledRestore() => _restoreMarker.exists();

  /// The startup restore receipt stays on this profile across app launches.
  /// Pending or damaged restore state must fail closed before import review.
  Future<String> importReviewGeneration() async {
    if (await hasScheduledRestore()) {
      throw StateError('A backup restore is pending');
    }
    if (!await _restoreStatus.exists()) return 'initial';
    final receipt = await completedRestore();
    if (receipt == null) throw StateError('Restore receipt is not ready');
    return receipt.openedAt.toUtc().toIso8601String();
  }

  Future<BackupRecord?> restorationRecoveryBackup() async {
    if (!await _restoreStatus.exists()) return null;
    final data = jsonDecode(await _restoreStatus.readAsString()) as Map;
    final filename = data['beforeRestore'];
    if (filename == null) return null;
    if (filename is! String ||
        !filename.startsWith('before-restore-') ||
        !_managedName.hasMatch(filename) ||
        path.basename(filename) != filename ||
        data['beforeRestoreSha256'] is! String) {
      throw StateError(
        'The restore recovery receipt is damaged. Preserve all snapshots.',
      );
    }
    final file = File(path.join(backupDirectory.path, filename));
    if (!await file.exists() ||
        await Isolate.run(() => _hashFile(file.path)) !=
            data['beforeRestoreSha256']) {
      throw StateError(
        'The original Before Restore snapshot is missing or changed. Preserve the profile and recover that snapshot first.',
      );
    }
    return (await list()).singleWhere(
      (r) => path.equals(r.file.path, file.path),
    );
  }

  Future<bool> restoreAwaitingOpen() async {
    if (!await _restoreStatus.exists()) return false;
    final status = jsonDecode(await _restoreStatus.readAsString());
    return status is Map && status['state'] == 'applied';
  }

  Future<String?> restoreStatus() async {
    if (!await _restoreStatus.exists()) return null;
    try {
      final data = jsonDecode(await _restoreStatus.readAsString());
      if (data is! Map ||
          data['state'] != 'opened' ||
          data['backup'] is! String) {
        return null;
      }
      return 'The selected backup was restored and its database opened successfully.';
    } catch (_) {
      return null;
    }
  }

  Future<void> markRestoreOpened() async {
    if (!await _restoreStatus.exists()) return;
    final data = jsonDecode(await _restoreStatus.readAsString());
    if (data is! Map ||
        data['state'] != 'applied' ||
        data['backup'] is! String) {
      return;
    }
    await _writeRestoreJson(_restoreStatus, {
      'state': 'opened',
      'backup': data['backup'],
      'openedAt': DateTime.now().toUtc().toIso8601String(),
      if (data['beforeRestore'] != null) 'beforeRestore': data['beforeRestore'],
      if (data['beforeRestoreSha256'] != null)
        'beforeRestoreSha256': data['beforeRestoreSha256'],
      if (data['cloudTransfer'] != null) 'cloudTransfer': data['cloudTransfer'],
    });
  }

  Future<
    ({String backup, DateTime openedAt, Map<String, dynamic>? cloudTransfer})?
  >
  completedRestore() async {
    if (!await _restoreStatus.exists()) return null;
    final data = jsonDecode(await _restoreStatus.readAsString());
    if (data is! Map ||
        data['state'] != 'opened' ||
        data['backup'] is! String) {
      return null;
    }
    final time = DateTime.tryParse('${data['openedAt']}');
    return time == null
        ? null
        : (
            backup: data['backup'] as String,
            openedAt: time,
            cloudTransfer: (data['cloudTransfer'] as Map?)
                ?.cast<String, dynamic>(),
          );
  }

  /// Personalization from a cloud restore is applied only after the replaced
  /// database has opened and migrated. Credentials and privacy stay local.
  Future<String?> restoredPortableSettings() async {
    if (!await _restoreStatus.exists()) return null;
    final data = jsonDecode(await _restoreStatus.readAsString());
    if (data is Map && data['state'] == 'applied') {
      return data['portableSettings'] as String?;
    }
    return null;
  }

  Future<BackupSummary> summarize(BackupRecord selected) async {
    final filePath = selected.file.path;
    return Isolate.run(() => _summarizeSnapshot(filePath));
  }

  Future<void> scheduleRestore(
    BackupRecord selected, {
    required int appSchemaVersion,
    String? portableSettings,
    String? expectedLocalFingerprint,
    String? expectedLocalPreferences,
    Map<String, dynamic>? cloudTransfer,
  }) async {
    if (await _restoreMarker.exists()) {
      throw StateError('A restore is already scheduled. Cancel it first.');
    }
    final filename = path.basename(selected.file.path);
    if (!_managedName.hasMatch(filename) ||
        path.normalize(selected.file.absolute.path).toLowerCase() !=
            path
                .normalize(path.join(backupDirectory.absolute.path, filename))
                .toLowerCase()) {
      throw ArgumentError(
        'Select a managed backup in the Todorbit backup folder',
      );
    }
    final selectedPath = selected.file.path;
    final verifiedSchema = await Isolate.run(
      () => _inspectSnapshot(selectedPath),
    );
    await Isolate.run(() => _validateLifeManagerSnapshot(selectedPath));
    if (verifiedSchema < 1 ||
        verifiedSchema > appSchemaVersion ||
        verifiedSchema != selected.schemaVersion) {
      throw StateError('Backup schema is unsupported or changed');
    }
    final stat = await selected.file.stat();
    if (stat.size != selected.bytes) {
      throw StateError('Backup changed. Reload the list.');
    }
    final digest = await Isolate.run(() => _hashFile(selectedPath));
    await withRestoreFence(() async {
      if (await _restoreMarker.exists()) {
        throw StateError('A restore is already scheduled. Cancel it first.');
      }
      if (expectedLocalFingerprint != null &&
          await databaseFingerprint(databaseFile.path) !=
              expectedLocalFingerprint) {
        throw StateError(
          'Local data changed during review. Review the backup again before replacing it.',
        );
      }
      if (expectedLocalPreferences != null &&
          await profilePreferencesFingerprint(databaseFile.parent) !=
              expectedLocalPreferences) {
        throw StateError(
          'Local preferences changed during review. Review the backup again.',
        );
      }
      final temporary = File('${_restoreMarker.path}.tmp');
      if (await temporary.exists()) await temporary.delete();
      await temporary.writeAsString(
        jsonEncode({
          'filename': filename,
          'bytes': stat.size,
          'modified_us': stat.modified.toUtc().microsecondsSinceEpoch,
          'schema': verifiedSchema,
          'sha256': digest,
          'portableSettings': ?portableSettings,
          'expectedLocalFingerprint': ?expectedLocalFingerprint,
          'expectedLocalPreferences': ?expectedLocalPreferences,
          'cloudTransfer': ?cloudTransfer,
        }),
        flush: true,
      );
      await temporary.rename(_restoreMarker.path);
    });
  }

  Future<void> cancelScheduledRestore() async {
    if (!await _restoreMarker.exists()) return;
    await withRestoreFence(() async {
      if (await _restoreMarker.exists()) await _restoreMarker.delete();
    });
  }

  /// Call before opening Drift. The caller first closes the native widget.
  Future<BackupRecord?> applyScheduledRestore({
    required int appSchemaVersion,
  }) async {
    if (!await _restoreMarker.exists()) return null;
    return withRestoreFence(
      () => _applyScheduledRestore(appSchemaVersion: appSchemaVersion),
    );
  }

  Future<BackupRecord?> _applyScheduledRestore({
    required int appSchemaVersion,
  }) async {
    if (!await _restoreMarker.exists()) return null;
    final marker = (jsonDecode(await _restoreMarker.readAsString()) as Map)
        .cast<String, dynamic>();
    final filename = marker['filename'] as String;
    if (!_managedName.hasMatch(filename) ||
        path.basename(filename) != filename) {
      throw StateError('Invalid restore marker');
    }
    final snapshot = File(path.join(backupDirectory.path, filename));
    if (!await snapshot.exists()) {
      throw StateError('Scheduled backup is missing');
    }
    final stat = await snapshot.stat();
    if (stat.size != marker['bytes'] ||
        stat.modified.toUtc().microsecondsSinceEpoch != marker['modified_us']) {
      throw StateError('Scheduled backup changed after review');
    }
    final snapshotPath = snapshot.path;
    final digest = await Isolate.run(() => _hashFile(snapshotPath));
    if (digest != marker['sha256']) {
      throw StateError('Scheduled backup content changed after review');
    }
    final sourceSchema = await Isolate.run(
      () => _inspectSnapshot(snapshotPath),
    );
    await Isolate.run(() => _validateLifeManagerSnapshot(snapshotPath));
    if (sourceSchema != marker['schema'] ||
        sourceSchema < 1 ||
        sourceSchema > appSchemaVersion) {
      throw StateError('Scheduled backup schema is unsupported or changed');
    }
    final widgetBundle = await Isolate.run(
      () => _snapshotWidgets(snapshotPath),
    );
    if (widgetBundle != null) {
      WidgetConfigurationStore.validateBundle(widgetBundle);
    }
    // SQLite backup is atomic, but process death can occur before the receipt
    // is written. A durable intent and exact logical digest let startup finish
    // an already-applied restore without replacing the original recovery copy.
    final incomingFingerprint = await databaseFingerprint(snapshotPath);
    final targetPath = databaseFile.path;
    final alreadyApplied =
        marker['replacementStarted'] == true &&
        marker['incomingFingerprint'] == incomingFingerprint &&
        await databaseFingerprint(databaseFile.path) == incomingFingerprint;
    BackupRecord? rollback;
    if (!alreadyApplied) {
      rollback = await createBackup(BackupKind.beforeRestore);
      marker['beforeRestore'] = path.basename(rollback.file.path);
      final rollbackPath = rollback.file.path;
      marker['beforeRestoreSha256'] = await Isolate.run(
        () => _hashFile(rollbackPath),
      );
      if (marker['expectedLocalPreferences'] case final String expected) {
        if (await profilePreferencesFingerprint(databaseFile.parent) !=
            expected) {
          throw StateError(
            'Local preferences changed after restore review. Nothing was replaced. Cancel the pending restore and review it again.',
          );
        }
      }
      // Check the consistent recovery snapshot, immediately before replacement.
      // A write after confirmation must not be silently overwritten on restart.
      if (marker['expectedLocalFingerprint'] case final String expected) {
        if (await databaseFingerprint(rollback.file.path) != expected) {
          throw StateError(
            'Local data changed after restore review. Nothing was replaced. Cancel the pending restore and review it again.',
          );
        }
      }
      final expectedFingerprint =
          marker['expectedLocalFingerprint'] as String? ??
          await databaseFingerprint(rollback.file.path);
      // Also bind legacy/local restores before replacement. A retry after an
      // interrupted finalization must refuse subsequent target edits.
      marker['expectedLocalFingerprint'] = expectedFingerprint;
      marker['replacementStarted'] = true;
      marker['incomingFingerprint'] = incomingFingerprint;
      await _writeRestoreJson(_restoreMarker, marker);
      await Isolate.run(
        () => _restoreSnapshot(
          snapshotPath,
          targetPath,
          expectedFingerprint: expectedFingerprint,
        ),
      );
    }
    await Isolate.run(
      () => _quarantineRestoredSync(targetPath, incomingFingerprint),
    );
    final restoredSchema = await Isolate.run(
      () => _inspectSnapshot(targetPath),
    );
    if (restoredSchema != sourceSchema) {
      throw StateError('Restored database failed schema verification');
    }
    if (widgetBundle != null) {
      await WidgetConfigurationStore(databaseFile.parent)
          .importBundle(widgetBundle);
    }
    await _writeRestoreJson(_restoreStatus, {
      'state': 'applied',
      'backup': filename,
      if (marker['beforeRestore'] != null)
        'beforeRestore': marker['beforeRestore'],
      if (marker['beforeRestoreSha256'] != null)
        'beforeRestoreSha256': marker['beforeRestoreSha256'],
      if (marker['cloudTransfer'] != null)
        'cloudTransfer': marker['cloudTransfer'],
      if (marker['portableSettings'] != null)
        'portableSettings': marker['portableSettings'],
    });
    await _restoreMarker.delete();
    return rollback;
  }

  Future<void> _writeRestoreJson(File file, Map<String, dynamic> value) async {
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(value), flush: true);
    await temporary.rename(file.path);
  }
}

DateTime _timeFromFilename(String name) {
  final value = name.substring(
    name.lastIndexOf('-') + 1,
    name.length - '.sqlite'.length,
  );
  final microseconds = int.parse(value.substring(15, 21));
  return DateTime.utc(
    int.parse(value.substring(0, 4)),
    int.parse(value.substring(4, 6)),
    int.parse(value.substring(6, 8)),
    int.parse(value.substring(9, 11)),
    int.parse(value.substring(11, 13)),
    int.parse(value.substring(13, 15)),
    microseconds ~/ 1000,
    microseconds % 1000,
  );
}

String _stamp(DateTime instant) =>
    '${instant.year.toString().padLeft(4, '0')}'
    '${instant.month.toString().padLeft(2, '0')}'
    '${instant.day.toString().padLeft(2, '0')}T'
    '${instant.hour.toString().padLeft(2, '0')}'
    '${instant.minute.toString().padLeft(2, '0')}'
    '${instant.second.toString().padLeft(2, '0')}'
    '${(instant.millisecond * 1000 + instant.microsecond).toString().padLeft(6, '0')}Z';

void _validateLifeManagerSnapshot(String filePath) {
  final connection = sqlite.sqlite3.open(
    filePath,
    mode: sqlite.OpenMode.readOnly,
  );
  try {
    final schema =
        connection.select('PRAGMA user_version').single.values.single as int;
    if (schema < 1) {
      throw StateError('Snapshot is not a Todorbit database');
    }
    final names = connection
        .select("SELECT name FROM sqlite_master WHERE type='table'")
        .map((row) => row['name'] as String)
        .toSet();
    final required = <String>{'tasks', 'categories', 'projects'};
    if (schema >= 24) {
      required.addAll({
        'sync_batches',
        'sync_remote_objects',
        'sync_mutation_groups',
      });
    }
    if (schema >= 23) {
      required.addAll({
        'sync_capture_context',
        'sync_journal',
        'sync_entity_heads',
      });
    }
    if (schema >= 2) {
      required.add('fixed_events');
    }
    if (schema >= 22) {
      required.add('task_reminder_deliveries');
    }
    if (schema >= 21) {
      required.add('event_detail_types');
    }
    if (schema >= 3) {
      required.add('work_sessions');
    }
    if (schema >= 4) {
      required.addAll({
        'availability_windows',
        'availability_exceptions',
        'scheduling_operations',
        'scheduling_changes',
      });
    }
    if (schema >= 5) {
      required.addAll({
        'task_sequences',
        'sequence_tasks',
        'task_dependencies',
      });
    }
    if (schema >= 6) {
      required.addAll({'recurrence_series', 'recurrence_occurrences'});
    }
    if (schema >= 7) {
      required.addAll({'series_edit_history', 'recurrence_collision_history'});
    }
    if (schema >= 8) {
      required.addAll({
        'habits',
        'habit_entries',
        'habit_rest_days',
        'habit_entry_history',
      });
    }
    if (schema >= 9) {
      required.addAll({
        'goals',
        'goal_milestones',
        'goal_progress_entries',
        'goal_task_links',
        'goal_project_links',
        'goal_habit_links',
      });
    }
    if (schema >= 10) {
      required.addAll({'timer_runs', 'time_entries', 'time_entry_history'});
    }
    if (schema >= 11) {
      required.add('templates');
    }
    if (schema >= 12) {
      required.add('saved_views');
    }
    if (schema >= 13) {
      required.add('deletion_tombstones');
    }
    if (schema >= 14) {
      required.addAll({'notification_settings', 'notification_deliveries'});
    }
    if (schema >= 15) required.add('task_resources');
    if (schema >= 29) required.add('task_resource_subtasks');
    if (schema >= 30) required.add('smart_import_receipts');
    if (schema >= 16) required.add('event_occurrence_changes');
    if (schema >= 17) required.add('entity_icons');
    if (schema >= 18) {
      required.add('task_parent_links');
      required.add('task_checklist');
    }
    if (schema >= 19) {
      required.addAll({
        'progressive_plans',
        'progressive_plan_steps',
        'progressive_plan_assignments',
      });
    }
    if (schema >= 20) required.add('event_reminder_deliveries');
    if (!names.containsAll(required)) {
      throw StateError('Snapshot is not a Todorbit database');
    }
    if (schema >= 25) {
      for (final entry in const {
        'sync_capture_context': {'visible_json'},
        'sync_journal': {'visible_json'},
        'sync_entity_heads': {'visible_heads_json'},
        'sync_mutation_groups': {'materialized', 'blocked_reason'},
        'sync_batches': {'superseded'},
      }.entries) {
        final columns = connection
            .select('PRAGMA table_info("${entry.key}")')
            .map((row) => row['name'])
            .toSet();
        if (!columns.containsAll(entry.value)) {
          throw StateError('Snapshot has incomplete sync visibility metadata');
        }
      }
    }
    if (connection.select('PRAGMA foreign_key_check').isNotEmpty) {
      throw StateError('Snapshot has broken record relationships');
    }
    if (schema >= 28) {
      if (!names.contains('alarm_rules')) {
        throw StateError('Snapshot is missing alarm configuration');
      }
      for (final row in connection.select(
        'SELECT config_json FROM alarm_rules',
      )) {
        AlarmConfig.fromJson(
          (jsonDecode(row['config_json'] as String) as Map)
              .cast<String, dynamic>(),
        );
      }
    }
    if (schema >= 27) {
      final groupColumns = connection
          .select('PRAGMA table_info(task_checklist_groups)')
          .map((r) => r['name'])
          .toSet();
      if (!names.contains('task_checklist_groups') ||
          !groupColumns.containsAll({
            'id',
            'task_id',
            'title',
            'position',
            'created_at',
            'updated_at',
          }) ||
          !connection
              .select('PRAGMA table_info(fixed_events)')
              .any((r) => r['name'] == 'project_id') ||
          !connection
              .select('PRAGMA table_info(task_checklist)')
              .any((r) => r['name'] == 'group_id')) {
        throw StateError(
          'Snapshot has incomplete event project or checklist relationships',
        );
      }
      if (connection.select('''SELECT 1 FROM task_checklist i
          JOIN task_checklist_groups g ON g.id=i.group_id
          WHERE i.task_id != g.task_id LIMIT 1''').isNotEmpty ||
          connection.select('''SELECT 1 FROM fixed_events e
          JOIN projects p ON p.id=e.project_id
          WHERE e.category_id IS NOT p.category_id LIMIT 1''').isNotEmpty ||
          connection.select(
            r'''SELECT 1 FROM event_occurrence_changes o
          LEFT JOIN projects p ON p.id=json_extract(o.payload_json,'$.projectId')
          WHERE json_extract(o.payload_json,'$.projectId') IS NOT NULL AND
          (p.id IS NULL OR p.category_id IS NOT json_extract(o.payload_json,'$.categoryId')) LIMIT 1''',
          ).isNotEmpty) {
        throw StateError(
          'Snapshot has inconsistent event project or checklist assignments',
        );
      }
    }
    if (schema >= 26 &&
        (!names.contains('portable_preferences') ||
            !connection
                .select('PRAGMA table_info(sync_journal)')
                .any((r) => r['name'] == 'intent') ||
            !connection
                .select('PRAGMA table_info(timer_runs)')
                .any((r) => r['name'] == 'owner_device_id'))) {
      throw StateError(
        'Snapshot has incomplete portable preference or timer ownership metadata',
      );
    }
    if (schema >= 22) {
      final columns = connection
          .select('PRAGMA table_info(tasks)')
          .map((r) => r['name']);
      if (!columns.contains('notification_json')) {
        throw StateError('Missing task notification configuration');
      }
      for (final row in connection.select(
        'SELECT notification_json FROM tasks',
      )) {
        TaskNotification.fromJson(
          jsonDecode(row['notification_json'] as String)
              as Map<String, dynamic>,
        );
      }
    }
    if (schema >= 15) {
      if (connection
          .select(
            "SELECT 1 FROM task_resources WHERE kind='managed' AND length(content)>16777216 LIMIT 1",
          )
          .isNotEmpty) {
        throw StateError('Snapshot has an oversized managed attachment');
      }
      final statement = connection.prepare(
        "SELECT id, byte_size, sha256, original_name, content FROM task_resources WHERE kind='managed'",
      );
      try {
        final cursor = statement.selectCursor();
        while (cursor.moveNext()) {
          final row = cursor.current;
          final bytes = row['content'] as List<int>;
          final originalName = row['original_name'] as String;
          if (originalName.isEmpty ||
              originalName == '.' ||
              originalName == '..' ||
              RegExp(r'[<>:"/\\|?*\x00-\x1F]').hasMatch(originalName)) {
            throw StateError('Snapshot has an unsafe attachment filename');
          }
          if (bytes.length != row['byte_size'] ||
              sha256.convert(bytes).toString() != row['sha256']) {
            throw StateError('Snapshot has a damaged managed attachment');
          }
        }
      } finally {
        statement.close();
      }
    }
  } finally {
    connection.close();
  }
}

int _inspectSnapshot(String sourcePath) {
  final connection = sqlite.sqlite3.open(
    sourcePath,
    mode: sqlite.OpenMode.readOnly,
  );
  try {
    // Startup can overlap WAL recovery or a bounded background writer. Keep
    // integrity checks mandatory, but allow the same wait as AppDatabase.
    connection.execute('PRAGMA busy_timeout = 5000');
    final result = connection.select('PRAGMA quick_check');
    if (result.length != 1 || result.single.values.single != 'ok') {
      throw StateError('SQLite integrity check failed for $sourcePath');
    }
    return connection.select('PRAGMA user_version').single.values.single as int;
  } finally {
    connection.close();
  }
}

int _writeSnapshot(
  String sourcePath,
  String destinationPath, {
  bool includeWidgets = true,
}) {
  final source = sqlite.sqlite3.open(
    sourcePath,
    mode: sqlite.OpenMode.readOnly,
  );
  try {
    source.execute('PRAGMA busy_timeout = 5000');
    final result = source.select('PRAGMA quick_check');
    if (result.length != 1 || result.single.values.single != 'ok') {
      throw StateError('Source database integrity check failed');
    }
    final escaped = destinationPath.replaceAll("'", "''");
    source.execute("VACUUM INTO '$escaped'");
  } finally {
    source.close();
  }
  if (!includeWidgets) return _inspectSnapshot(destinationPath);
  final bundle = WidgetConfigurationStore(Directory(path.dirname(sourcePath)))
      .exportBundle();
  final snapshot = sqlite.sqlite3.open(destinationPath);
  try {
    snapshot.execute(
      'CREATE TABLE IF NOT EXISTS backup_widget_personalization (id INTEGER PRIMARY KEY CHECK(id=1),json TEXT NOT NULL)',
    );
    snapshot.execute(
      'INSERT OR REPLACE INTO backup_widget_personalization VALUES(1,?)',
      [jsonEncode(bundle)],
    );
  } finally {
    snapshot.close();
  }
  return _inspectSnapshot(destinationPath);
}

Future<void> _restoreSnapshot(
  String snapshotPath,
  String targetPath, {
  String? expectedFingerprint,
}) async {
  final source = sqlite.sqlite3.open(
    snapshotPath,
    mode: sqlite.OpenMode.readOnly,
  );
  final target = sqlite.sqlite3.open(targetPath);
  try {
    target.execute('PRAGMA busy_timeout=0');
    target.execute('PRAGMA locking_mode=EXCLUSIVE');
    target.select('PRAGMA quick_check');
    if (expectedFingerprint != null) {
      // Exclusive locking mode retains this lock until close, spanning the
      // fingerprint comparison and SQLite backup. Other writers cannot race it.
      target.execute('BEGIN EXCLUSIVE');
      target.execute('COMMIT');
      if (databaseContentsFingerprint(target) != expectedFingerprint) {
        throw StateError(
          'Local data changed before replacement. Nothing was replaced; review the restore again.',
        );
      }
    }
    await source.backup(target, nPage: -1).drain<void>();
    // The envelope table belongs to the snapshot, not the planner schema.
    target.execute('DROP TABLE IF EXISTS backup_widget_personalization');
  } finally {
    target.close();
    source.close();
  }
}

void _quarantineRestoredSync(String filename, String expectedFingerprint) {
  final database = sqlite.sqlite3.open(filename);
  try {
    database.execute('BEGIN EXCLUSIVE');
    if (databaseContentsFingerprint(database) != expectedFingerprint) {
      throw StateError(
        'Restored data changed before finalization. Keep the recovery snapshots and review the pending restore.',
      );
    }
    if (database
        .select(
          "SELECT 1 FROM sqlite_schema WHERE type='table' AND name='sync_capture_context'",
        )
        .isNotEmpty) {
      database.execute(
        'UPDATE sync_capture_context SET capture_enabled=0,applying_remote=0,restore_quarantined=1 WHERE id=1',
      );
    }
    database.execute('COMMIT');
  } finally {
    database.close();
  }
}

BackupSummary _summarizeSnapshot(String snapshotPath) {
  _validateLifeManagerSnapshot(snapshotPath);
  final database = sqlite.sqlite3.open(
    snapshotPath,
    mode: sqlite.OpenMode.readOnly,
  );
  try {
    final tables = database
        .select("SELECT name FROM sqlite_master WHERE type='table'")
        .map((row) => row['name'] as String)
        .toSet();
    final counts = <String, int>{};
    for (final (table, label) in <(String, String)>[
      ('tasks', 'tasks'),
      ('fixed_events', 'events'),
      ('categories', 'categories'),
      ('projects', 'projects'),
      ('habits', 'habits'),
      ('goals', 'goals'),
      ('work_sessions', 'work sessions'),
      ('recurrence_series', 'task recurrence series'),
    ]) {
      if (tables.contains(table)) {
        counts[label] =
            database
                    .select('SELECT COUNT(*) AS count FROM $table')
                    .single['count']
                as int;
      }
    }
    return BackupSummary(counts);
  } finally {
    database.close();
  }
}

Future<String> _hashFile(String filePath) async =>
    (await sha256.bind(File(filePath).openRead()).first).toString();

Map<String, dynamic>? _snapshotWidgets(String filename) {
  final db = sqlite.sqlite3.open(filename, mode: sqlite.OpenMode.readOnly);
  try {
    if (db
        .select(
          "SELECT name FROM sqlite_master WHERE name='backup_widget_personalization'",
        )
        .isEmpty) {
      return null;
    }
    final rows = db.select(
      'SELECT json FROM backup_widget_personalization WHERE id=1',
    );
    if (rows.isEmpty) return null;
    final raw = rows.single['json'] as String;
    if (utf8.encode(raw).length > 1200 * 1024) {
      throw const FormatException('Widget personalization too large');
    }
    return jsonDecode(raw) as Map<String, dynamic>;
  } finally {
    db.close();
  }
}
