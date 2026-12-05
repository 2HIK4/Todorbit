import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

import '../data/resumable_update_download.dart';
import '../data/signed_update_feed.dart';
import '../data/software_update_service.dart';

enum UpdatePhase {
  idle,
  checking,
  current,
  available,
  downloading,
  verifying,
  ready,
  installing,
  offline,
  failed,
}

class UpdateDevice {
  const UpdateDevice(this.version, this.build, this.targets);

  final String version;
  final int build;
  final List<UpdateTarget> targets;

  SignedUpdatePackage? select(SignedUpdateRelease? release) {
    if (release == null || release.build <= build) return null;
    final installed = UpdateVersion.parse(version);
    if (installed == null ||
        UpdateVersion.parse(release.version)!.compareTo(installed) < 0) {
      return null;
    }
    for (final target in targets) {
      final candidate = release.packages[target];
      if (candidate != null) return candidate;
    }
    return null;
  }
}

typedef UpdateVerification = Future<void> Function(
  SignedUpdateRelease release,
  SignedUpdatePackage package,
  File file,
);

typedef UpdateInstallation = Future<void> Function(
  SignedUpdateRelease release,
  SignedUpdatePackage package,
  File file,
  bool restart,
);

/// Owned by the application, so navigating away never cancels the transfer.
class UpdateController extends ChangeNotifier {
  UpdateController({
    required this.feed,
    required this.device,
    required this.store,
    required this.storage,
    required this.verify,
    required this.installPackage,
    required this.automaticDownloadAllowed,
    required this.checkSpace,
    this.closePlatform,
    this.pollInterval = const Duration(hours: 6),
  }) : transfer = ResumableUpdateDownload(approved: feed.allows);

  final SignedUpdateFeed feed;
  final UpdateDevice device;
  final UpdatePreferenceStore store;
  final Directory storage;
  final UpdateVerification verify;
  final UpdateInstallation installPackage;
  final Future<void> Function(int remainingBytes) checkSpace;
  final VoidCallback? closePlatform;
  final Future<bool> Function() automaticDownloadAllowed;
  final Duration pollInterval;
  final ResumableUpdateDownload transfer;

  UpdatePreferences? preferences;
  UpdatePhase phase = UpdatePhase.idle;
  SignedUpdateRelease? release;
  SignedUpdatePackage? package;
  int received = 0;
  String? message;
  File? _ready;
  bool _closed = false;
  bool _busy = false;
  Timer? _timer;
  Timer? _expiry;
  DateTime? _expires;
  DateTime? _next;
  int _failures = 0;
  bool _previousInstallFailed = false;
  bool get canInstallOnExit => ready && !_previousInstallFailed && !_busy;
  bool get busy => _busy;
  bool get available =>
      package != null && (_expires?.isAfter(DateTime.now()) ?? false);
  bool get ready => _ready != null && available;

  Future<void> start() async {
    if (_closed || preferences != null) return;
    await _run(() async {
      preferences = await store.load();
      final cached = await feed.cached();
      if (cached != null) {
        _apply(cached);
        final candidate = package;
        if (candidate != null) {
          final file = _file(candidate);
          final selected = release!;
          received = await transfer.saved(file, _identity(selected, candidate));
          if (received == candidate.size && await file.exists()) {
            await _verify(selected, candidate, file);
          }
        }
      }
    });
    if (preferences?.automaticChecks == true) {
      _schedule(const Duration(seconds: 4));
    }
  }

  void resume() {
    if (_closed || _busy || preferences?.automaticChecks != true) return;
    if (!(_next?.isAfter(DateTime.now()) ?? false)) {
      _schedule(const Duration(seconds: 4));
    }
  }

  void _schedule(Duration delay) {
    if (_closed) return;
    _timer?.cancel();
    _next = DateTime.now().add(delay);
    _timer = Timer(delay, () {
      if (_busy) {
        _schedule(const Duration(seconds: 15));
      } else {
        unawaited(check(automatic: true));
      }
    });
  }

  Future<void> setAutomatic(bool value) async {
    final current = preferences;
    if (current == null) return;
    await _run(() async {
      final next = current.copyWith(
        automaticChecks: value,
        automaticDownloads: value,
      );
      await store.save(next);
      preferences = next;
      _timer?.cancel();
      if (value) _schedule(Duration.zero);
    });
  }

  Future<void> check({bool automatic = false}) async {
    if (_closed ||
        _busy ||
        (automatic && preferences?.automaticChecks != true)) {
      return;
    }
    await _run(() async {
      phase = UpdatePhase.checking;
      _notify();
      await _refresh();
      if (available &&
          !ready &&
          preferences?.automaticDownloads == true &&
          await automaticDownloadAllowed()) {
        await _download();
      }
    });
    if (preferences?.automaticChecks == true) {
      final failed =
          phase == UpdatePhase.offline || phase == UpdatePhase.failed;
      _failures = failed ? (_failures + 1).clamp(1, 5) : 0;
      _schedule(
        failed ? Duration(minutes: 5 * (1 << (_failures - 1))) : pollInterval,
      );
    }
  }

  void _apply(SignedUpdateManifest manifest) {
    final selection = device.select(manifest.release);
    if (selection?.digest != package?.digest ||
        manifest.release?.build != release?.build) {
      received = 0;
      _ready = null;
      _previousInstallFailed = false;
    }
    package = selection;
    release = selection == null ? null : manifest.release;
    _expires = manifest.expires;
    _expiry?.cancel();
    _expiry = Timer(manifest.expires.difference(DateTime.now()), () {
      _notify();
    });
    phase = _ready != null
        ? UpdatePhase.ready
        : selection == null
        ? UpdatePhase.current
        : UpdatePhase.available;
    _notify();
  }

  Future<void> download() => _run(() async {
    await _refresh();
    if (available) await _download();
  });

  File _file(SignedUpdatePackage candidate) => File(
    path.join(storage.path, candidate.digest, candidate.uri.pathSegments.last),
  );

  Future<void> _refresh({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    _apply(await feed.refresh(timeout: timeout));
    if (_previousInstallFailed && ready) phase = UpdatePhase.failed;
  }

  Map<String, Object> _identity(
    SignedUpdateRelease release,
    SignedUpdatePackage package,
  ) => ResumableUpdateDownload.identity(
    package.uri,
    package.size,
    package.digest,
    '${release.version}+${release.build}',
  );

  Future<void> _download() async {
    final candidate = package!;
    final selected = release!;
    final target = _file(candidate);
    final existing = await transfer.saved(
      target,
      _identity(selected, candidate),
    );
    if (existing < candidate.size) await checkSpace(candidate.size - existing);
    phase = UpdatePhase.downloading;
    _notify();
    Future<File> fetch() => transfer.download(
      uri: candidate.uri,
      target: target,
      size: candidate.size,
      digest: candidate.digest,
      version: '${selected.version}+${selected.build}',
      progress: (done, total) {
        received = done;
        if (done == total) phase = UpdatePhase.verifying;
        _notify();
      },
    );
    File file;
    try {
      file = await fetch();
    } on UpdateResumeRejected {
      if (_closed) return;
      await transfer.discard(target);
      received = 0;
      await checkSpace(candidate.size);
      if (_closed || !available) return;
      file = await fetch();
    }
    await _verify(selected, candidate, file);
  }

  Future<void> _verify(
    SignedUpdateRelease selected,
    SignedUpdatePackage candidate,
    File file,
  ) async {
    if (_closed) return;
    phase = UpdatePhase.verifying;
    _notify();
    await verify(selected, candidate, file);
    _ready = file;
    final result = File(path.join(file.parent.path, 'last-install-result.txt'));
    _previousInstallFailed =
        await result.exists() &&
        (await result.readAsString()).startsWith('Update failed:');
    phase = _previousInstallFailed ? UpdatePhase.failed : UpdatePhase.ready;
  }

  Future<void> install({bool restart = true}) => _run(() async {
    if (!ready) return;
    if (!restart && _previousInstallFailed) return;
    // Authorization is checked again even when the package is already staged.
    await _refresh(
      timeout: restart
          ? const Duration(seconds: 15)
          : const Duration(milliseconds: 800),
    );
    if (!ready) return;
    phase = UpdatePhase.installing;
    _notify();
    await installPackage(release!, package!, _ready!, restart);
    phase = UpdatePhase.ready;
  });

  Future<void> _run(Future<void> Function() action) async {
    if (_closed || _busy) return;
    _busy = true;
    message = null;
    _notify();
    try {
      await action();
    } on SocketException {
      phase = UpdatePhase.offline;
    } on TimeoutException {
      phase = UpdatePhase.offline;
    } catch (error) {
      phase = UpdatePhase.failed;
      message = error.toString();
    } finally {
      _busy = false;
      _notify();
    }
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    _expiry?.cancel();
    transfer.pause();
    feed.close();
    closePlatform?.call();
    super.dispose();
  }
}
