import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

import 'private_test_environment.dart';

/// A fresh TodoPilot profile never selects Life Manager data by its presence.
/// The installer writes this marker only when upgrading an installed TodoPilot.
class ProfilePaths {
  static String? _androidRoot;

  static void configureAndroidRoot(String root) {
    if (!path.isAbsolute(root)) {
      throw StateError('Android private storage is unavailable');
    }
    _androidRoot = root;
  }

  static const markerName = 'legacy-profile.json';
  static const markerValue = 'todopilot-upgrade-v1';
  static const portableMarkerName = 'PORTABLE-MODE';

  static String dataRoot() {
    if (Platform.isAndroid) {
      return _androidRoot ??
          (throw StateError('Android profile has not been initialized'));
    }
    if (Platform.isWindows) {
      if (PrivateTestEnvironment.enabled) PrivateTestEnvironment.validate();
      return Platform.environment['APPDATA'] ??
          (throw StateError('Windows APPDATA directory is unavailable'));
    }
    if (Platform.isLinux) return linuxDataRoot(Platform.environment);
    final home = Platform.environment['HOME'];
    return Platform.environment['XDG_DATA_HOME'] ??
        (home == null
            ? throw StateError('User data directory is unavailable')
            : path.join(home, '.local', 'share'));
  }

  static String linuxDataRoot(Map<String, String> environment) {
    final data = environment['XDG_DATA_HOME'];
    if (data != null && path.posix.isAbsolute(data)) return data;
    final home = environment['HOME'];
    if (home == null || !path.posix.isAbsolute(home)) {
      throw StateError('Linux user data directory is unavailable');
    }
    return path.posix.join(home, '.local', 'share');
  }

  static Directory todoPilotDirectoryIn(String root) =>
      Directory(path.join(root, 'TodoPilot'));

  static Directory legacyDirectoryIn(String root) =>
      Directory(path.join(root, 'Life Manager'));

  static Directory? portableDirectoryIn(String root, String executablePath) {
    final executableDirectory = path.dirname(path.absolute(executablePath));
    if (!File(path.join(executableDirectory, portableMarkerName))
        .existsSync()) {
      return null;
    }
    final normalized = path.normalize(executableDirectory).toLowerCase();
    final digest = sha256
        .convert(utf8.encode(normalized))
        .toString()
        .substring(0, 16);
    return Directory(path.join(root, 'TodoPilot', 'portable-$digest'));
  }

  static bool usesLegacyProfileIn(String root) {
    final marker = File(path.join(todoPilotDirectoryIn(root).path, markerName));
    if (!marker.existsSync()) return false;
    try {
      final value = jsonDecode(marker.readAsStringSync());
      return value is Map &&
          value['profile'] == markerValue &&
          File(path.join(legacyDirectoryIn(root).path, 'life_manager.sqlite'))
              .existsSync();
    } catch (_) {
      return false;
    }
  }

  static Directory activeDirectoryIn(String root, {String? executablePath}) {
    if (PrivateTestEnvironment.enabled) {
      final expected = PrivateTestEnvironment.validate();
      if (!path.equals(root, path.join(expected.path, 'Roaming'))) {
        throw StateError('Private test data cannot use another root.');
      }
      // Fixed across private rebuilds; no legacy-profile selection.
      return Directory(path.join(expected.path, 'Profile'));
    }
    final portable = portableDirectoryIn(
      root,
      executablePath ?? Platform.resolvedExecutable,
    );
    if (portable != null) return portable;
    return usesLegacyProfileIn(root)
        ? legacyDirectoryIn(root)
        : todoPilotDirectoryIn(root);
  }

  static Directory activeDirectory() => activeDirectoryIn(dataRoot());

  static File legacyDatabaseIn(String root) =>
      File(path.join(legacyDirectoryIn(root).path, 'life_manager.sqlite'));
}
