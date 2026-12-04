/// Compile-time identity shared by Flutter and standalone Dart tooling.
abstract final class BuildIdentity {
  static const isDev =
      String.fromEnvironment('FLUTTER_APP_FLAVOR') == 'dev' ||
      bool.fromEnvironment('TODORBIT_DEV_BUILD');
  static const name = isDev ? 'Todorbit Dev' : 'Todorbit';
}
