import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:uuid/uuid.dart';

import '../data/build_identity.dart';
import '../data/signed_update_feed.dart';
import '../data/update_helper_launcher.dart';

typedef WindowsUpdateHandoff = Future<void> Function(
  Future<void> Function() authorize,
);

Future<void> finishWindowsUpdateHandoff({
  required WindowsUpdateHandoff fence,
  required Future<void> Function() checkExit,
  required Future<void> Function() closeCompanion,
  required Future<void Function()> Function() reserveInput,
  required Future<void> Function() closeProfile,
  required Future<void> Function() authorize,
  required void Function() showRecovery,
}) async {
  var shutdownStarted = false;
  void Function()? releaseInput;
  try {
    await fence(() async {
      await checkExit();
      await closeCompanion();
      releaseInput = await reserveInput();
      // Recheck changes made before the input barrier was rendered.
      await checkExit();
      shutdownStarted = true;
      await closeProfile();
    });
    await authorize();
  } catch (_) {
    if (shutdownStarted) {
      showRecovery();
    } else {
      releaseInput?.call();
    }
    rethrow;
  }
}

class WindowsUpdateInstall {
  WindowsUpdateInstall(this.checkExit, this.beforeExit);

  static const channel = MethodChannel('life_manager/window_theme');
  final Future<void> Function() checkExit;
  final WindowsUpdateHandoff beforeExit;
  final bundle = File(Platform.resolvedExecutable).parent;
  Future<bool> get portable =>
      File(path.join(bundle.path, 'PORTABLE-MODE')).exists();
  String get exe => BuildIdentity.isDev ? 'TodorbitDev.exe' : 'Todorbit.exe';

  Future<void> checkSpace(Directory directory, int bytes) async {
    final free = await channel.invokeMethod<int>(
      'updateFreeBytes',
      directory.path,
    );
    if (free == null || free < bytes) {
      throw StateError('Free up storage to finish the update.');
    }
  }

  Future<void> install(
    SignedUpdateRelease release,
    SignedUpdatePackage package,
    File file, {
    required bool restart,
  }) async {
    await checkExit();
    if (await file.length() != package.size ||
        (await sha256.bind(file.openRead()).first).toString() !=
            package.digest) {
      throw StateError('The saved update changed. Download it again.');
    }
    final isPortable = await portable;
    if (package.target !=
        (isPortable
            ? UpdateTarget.windowsPortable
            : UpdateTarget.windowsSetup)) {
      throw StateError('This update is for another installation type.');
    }

    Directory? stage;
    var authorizedStage = false;
    try {
      if (isPortable) {
        // The compressed package and extracted application may be on different
        // drives. Budget the expanded size at the actual installation path.
        final rootName = BuildIdentity.isDev ? 'Todorbit Dev' : 'Todorbit';
        final records = await Isolate.run(
          () => _portableSize(file.path, rootName),
        );
        await checkSpace(bundle.parent, records);
        final container = await bundle.parent.createTemp('.todorbit-stage-');
        stage = container;
        final destination = container.path;
        await Isolate.run(
          () => _extractPortable(file.path, rootName, destination),
        );
        for (final required in [
          exe,
          'PORTABLE-MODE',
          'flutter_windows.dll',
          'data/app.so',
          if (!BuildIdentity.isDev) 'TodorbitWidget.exe',
        ]) {
          if (!await File(path.join(destination, required)).exists()) {
            throw const FormatException(
              'Portable update is missing required files.',
            );
          }
        }
      }
      final script = File(path.join(file.parent.path, 'update-helper.ps1'));
      await script.writeAsString(
        await rootBundle.loadString('tools/update-helper.ps1'),
        flush: true,
      );
      final ready = File(
        path.join(file.parent.path, 'helper-ready-${const Uuid().v4()}.txt'),
      );
      final authorized = File('${ready.path}.authorized');
      final cancelled = File('${ready.path}.cancelled');
      await startUpdateHelper(
        script: script,
        readyFile: ready,
        resultFile: File(
          path.join(file.parent.path, 'last-install-result.txt'),
        ),
        arguments: [
          '-Mode',
          isPortable ? 'portable' : 'installed',
          '-Package',
          file.path,
          '-Target',
          bundle.path,
          '-Digest',
          package.digest,
          '-Size',
          '${package.size}',
          '-ParentPid',
          '$pid',
          '-ReadyFile',
          ready.path,
          '-ExpectedVersion',
          release.version,
          '-ExpectedBuild',
          '${release.build}',
          '-SignedFeed',
          if (BuildIdentity.isDev) '-Dev',
          if (!restart) '-NoRestart',
          if (stage != null) ...['-Stage', stage.path],
        ],
      );
      try {
        await beforeExit(() async {
          final pending = File('${authorized.path}.tmp');
          await pending.writeAsString('authorized', flush: true);
          await pending.rename(authorized.path);
          authorizedStage = true;
        });
      } catch (_) {
        try {
          await cancelled.writeAsString('cancelled', flush: true);
        } on FileSystemException {
          // The helper also refuses to install without authorization.
        }
        rethrow;
      }
      // The helper has locked the installation and waits for this process.
      exit(0);
    } finally {
      if (!authorizedStage && stage != null && await stage.exists()) {
        await stage.delete(recursive: true);
      }
    }
  }
}

int _portableSize(String archive, String root) =>
    _readPortable(archive, root, (_, total) => total);

void _extractPortable(String archive, String root, String destination) =>
    _readPortable(archive, root, (entries, _) {
      for (final entry in entries.files.where((entry) => entry.isFile)) {
        final relative = entry.name.replaceAll('\\', '/').split('/').skip(1);
        final target = File(path.joinAll([destination, ...relative]));
        target.parent.createSync(recursive: true);
        final stream = OutputFileStream(target.path);
        try {
          entry.writeContent(stream);
        } finally {
          stream.closeSync();
        }
      }
    });

T _readPortable<T>(
  String archivePath,
  String root,
  T Function(Archive, int) read,
) {
  final stream = InputFileStream(archivePath);
  try {
    final archive = ZipDecoder().decodeStream(stream, verify: true);
    final names = <String>{};
    final reserved = RegExp(
      r'^(CON|PRN|AUX|NUL|COM[0-9¹²³]|LPT[0-9¹²³])(\.|$)',
      caseSensitive: false,
    );
    var total = 0;
    if (archive.length > 4096) {
      throw const FormatException('Too many files in the portable update.');
    }
    for (final entry in archive) {
      final normalized = entry.name.replaceAll('\\', '/');
      final name = normalized.endsWith('/')
          ? normalized.substring(0, normalized.length - 1)
          : normalized;
      final parts = name.split('/');
      if (parts.first != root ||
          (parts.length == 1 && entry.isFile) ||
          entry.isSymbolicLink ||
          parts.any(
            (part) =>
                part.isEmpty ||
                part.endsWith('.') ||
                part.endsWith(' ') ||
                reserved.hasMatch(part) ||
                RegExp(r'[<>:"|?*\x00-\x1f]').hasMatch(part),
          ) ||
          !names.add(name.toLowerCase())) {
        throw const FormatException('Unsafe portable archive entry.');
      }
      if (RegExp(
        r'\.(sqlite|db)(-wal|-shm)?$|\.log$|\.pem$|\.key$',
        caseSensitive: false,
      ).hasMatch(name)) {
        throw const FormatException('Portable update contains private files.');
      }
      total += entry.size;
      if (entry.size < 0 || total > SignedUpdateFeed.maxPackageBytes) {
        throw const FormatException('Portable update exceeds its size limit.');
      }
    }
    return read(archive, total);
  } finally {
    stream.closeSync();
  }
}
