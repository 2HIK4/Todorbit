import 'package:flutter/services.dart';

abstract final class BuildIdentity {
  static const isDev =
      appFlavor == 'dev' || bool.fromEnvironment('TODORBIT_DEV_BUILD');
  static const name = isDev ? 'Todorbit Dev' : 'Todorbit';
}
