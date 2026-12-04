import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;

import '../data/build_identity.dart';
import '../data/private_test_environment.dart';
import '../data/profile_paths.dart';
import '../data/signed_update_feed.dart';
import '../data/software_update_service.dart';
import '../platform/android/android_platform.dart';
import '../platform/android/android_update_service.dart';
import '../platform/windows_update_install.dart';
import 'update_controller.dart';

Future<UpdateController?> openUpdateRuntime({
  required Future<void> Function() checkWindowsExit,
  required Future<void> Function() beforeWindowsExit,
}) async {
  if (PrivateTestEnvironment.enabled ||
      !(Platform.isWindows || Platform.isAndroid)) {
    return null;
  }
  const endpoint = String.fromEnvironment('TODORBIT_UPDATE_FEED');
  const key = String.fromEnvironment('TODORBIT_UPDATE_PUBLIC_KEY');
  if (endpoint.isEmpty || key.isEmpty) return null;
  final profile = ProfilePaths.activeDirectory();
  final manifest = SignedUpdateFeed(
    endpoint: Uri.parse(endpoint),
    track: BuildIdentity.isDev ? UpdateTrack.dev : UpdateTrack.public,
    publicKey: base64Decode(key),
    cache: File(path.join(profile.path, 'updates', 'signed-feed.json')),
  );
  final store = UpdatePreferenceStore.forActiveProfile();
  bool getAutomaticLocalFeed() =>
      manifest.track == UpdateTrack.dev &&
      manifest.endpoint.host == '127.0.0.1';

  try {
    if (Platform.isWindows) {
      final windows = WindowsUpdateInstall(checkWindowsExit, beforeWindowsExit);
      const channel = WindowsUpdateInstall.channel;
      final version = (await channel.invokeMethod<String>('getVersion'))!;
      final build = (await channel.invokeMethod<int>('getBuildNumber'))!;
      final portable = await windows.portable;
      final storage = Directory(path.join(profile.path, 'updates', 'packages'));
      return UpdateController(
        feed: manifest,
        store: store,
        storage: storage,
        device: UpdateDevice(version, build, [
          portable ? UpdateTarget.windowsPortable : UpdateTarget.windowsSetup,
        ]),
        automaticDownloadAllowed: () async =>
            getAutomaticLocalFeed() ||
            await channel.invokeMethod<bool>('updateUnmetered') == true,
        checkSpace: (remainingBytes) async {
          await storage.create(recursive: true);
          await windows.checkSpace(storage, remainingBytes + 16 * 1024 * 1024);
        },
        verify: (_, _, _) async {},
        installPackage: (release, package, file, restart) =>
            windows.install(release, package, file, restart: restart),
      );
    }
    final android = await AndroidUpdateDevice.load();
    final directory = android.directory;
    if (directory == null || android.distribution == 'play') {
      manifest.close();
      return null;
    }
    final service = AndroidUpdateService();
    AndroidUpdateRelease apk(
      SignedUpdateRelease release,
      SignedUpdatePackage package,
    ) => AndroidUpdateRelease(
      tag: 'v${release.version}',
      versionName: release.version,
      versionCode: release.build,
      notes: release.notes,
      uri: package.uri,
      size: package.size,
      sha256Digest: package.digest,
      publishedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
    return UpdateController(
      feed: manifest,
      store: store,
      storage: Directory(directory),
      device: UpdateDevice(android.versionName, android.versionCode, [
        for (final abi in android.abis)
          if (abi == 'arm64-v8a')
            UpdateTarget.androidArm64
          else if (abi == 'x86_64')
            UpdateTarget.androidX64,
        if (android.abis.any((abi) => abi == 'arm64-v8a' || abi == 'x86_64'))
          UpdateTarget.androidUniversal,
      ]),
      automaticDownloadAllowed: () async =>
          getAutomaticLocalFeed() ||
          await AndroidPlatform.channel.invokeMethod<bool>('updateUnmetered') ==
              true,
      checkSpace: (remainingBytes) async {
        final current = await AndroidUpdateDevice.load();
        if (current.freeBytes < remainingBytes + 16 * 1024 * 1024) {
          throw StateError('Free up storage to finish the update.');
        }
      },
      verify: (release, package, file) =>
          service.verify(apk(release, package), file),
      installPackage: (release, package, file, _) async {
        final device = await AndroidUpdateDevice.load();
        if (!device.canInstall && !await service.requestInstallPermission()) {
          throw StateError(
            'Allow Todorbit to install updates in Android Settings.',
          );
        }
        final result = await service.install(apk(release, package), file);
        if (result == 'failed') {
          throw StateError('Android could not install the update.');
        }
      },
      closePlatform: service.close,
    );
  } catch (_) {
    manifest.close();
    rethrow;
  }
}
