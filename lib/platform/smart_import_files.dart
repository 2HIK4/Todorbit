import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;

import '../domain/smart_import/import_document.dart';
import '../domain/smart_import/todorbit_v1.dart';

const smartImportEnabled = bool.fromEnvironment(
  'TODORBIT_SMART_IMPORT_ENABLED',
);

/// Delivers a local Windows path or bounded bytes read from an Android grant.
class SmartImportFiles {
  const SmartImportFiles();
  static const channel = MethodChannel('todorbit/smart_import');
  static const _windowsPicker = MethodChannel('life_manager/file_dialog');

  static Object? _owner;

  Future<void> listen(
    Object owner,
    Future<void> Function(MethodCall) handler, {
    String? profile,
  }) async {
    _owner = owner;
    channel.setMethodCallHandler(handler);
    await channel.invokeMethod<void>('ready', profile);
  }

  void stopListening(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    channel.setMethodCallHandler(null);
  }

  Future<Object?> take() => channel.invokeMethod<Object>('take');

  Future<void> acknowledge() => channel.invokeMethod<void>('acknowledge');

  Future<Object?> pick() => Platform.isAndroid
      ? channel.invokeMethod<Uint8List>('pick')
      : _windowsPicker.invokeMethod<String>('openSmartImport');

  Future<ImportDocument> read(Object delivery) async {
    if (delivery is Uint8List) {
      return const TodorbitV1Adapter().read(Stream.value(delivery));
    }
    if (delivery is! String ||
        path.windows.extension(delivery).toLowerCase() !=
            todorbitImportExtension) {
      throw const TodorbitFileException(TodorbitFileProblem.extension);
    }
    // Require a drive path and reject literal UNC or device namespaces and
    // alternate data streams. The imported document contains no path inputs.
    final local = delivery.startsWith(r'\\?\')
        ? delivery.substring(4)
        : delivery;
    if (!RegExp(r'^[A-Za-z]:[\\/]').hasMatch(local) ||
        local.substring(2).contains(':') ||
        local.contains('\u0000') ||
        delivery.length > 32767) {
      throw const TodorbitFileException(TodorbitFileProblem.unavailable);
    }
    final file = File(delivery);
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw const TodorbitFileException(TodorbitFileProblem.unavailable);
    }
    return const TodorbitV1Adapter().read(file.openRead());
  }
}
