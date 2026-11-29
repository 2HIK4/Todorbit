import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

import '../../domain/smart_import/import_document.dart';
import '../../domain/smart_import/import_draft.dart';

class ImportDraftDamaged implements Exception {
  const ImportDraftDamaged();
}

class ImportDraftBusy implements Exception {
  const ImportDraftBusy();
}

typedef ImportCheckpoint = ({int sequence, ImportDraft? draft});

/// Profile-local storage. Each replace writes the inactive slot, preserving
/// the previous slot until a full, flushed checkpoint is in place.
class ImportDraftStore {
  ImportDraftStore(Directory profile)
    : _root = Directory(path.join(profile.absolute.path, 'smart_import'));

  final Directory _root;
  static final _active = <String>{};

  Future<T> withLock<T>(Future<T> Function(ImportDraftStorage) action) async {
    final key = Platform.isWindows ? _root.path.toLowerCase() : _root.path;
    if (!_active.add(key)) throw const ImportDraftBusy();
    try {
      return await _withFileLock(action);
    } finally {
      _active.remove(key);
    }
  }

  Future<T> _withFileLock<T>(
    Future<T> Function(ImportDraftStorage) action,
  ) async {
    final type = await FileSystemEntity.type(_root.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      await _root.create();
    } else if (type != FileSystemEntityType.directory) {
      throw const ImportDraftDamaged();
    }
    final lease = await _checkedFile(_root, 'draft.lock');
    final handle = await lease.open(mode: FileMode.append);
    try {
      await handle.lock(FileLock.exclusive);
      return await action(ImportDraftStorage._(_root));
    } finally {
      await handle.close();
    }
  }
}

Future<File> _checkedFile(Directory root, String name) async {
  final file = File(path.join(root.path, name));
  final type = await FileSystemEntity.type(file.path, followLinks: false);
  if (type != FileSystemEntityType.file &&
      type != FileSystemEntityType.notFound) {
    throw const ImportDraftDamaged();
  }
  return file;
}

class ImportDraftStorage {
  ImportDraftStorage._(this._root);

  final Directory _root;
  static const _version = 1;
  static const _physicalLimit = 2 * ImportLimits.draftBytes + 256;

  Future<ImportCheckpoint> read({bool allowPrevious = false}) async {
    ImportCheckpoint? best;
    var damaged = false;
    for (var slot = 0; slot < 2; slot++) {
      final file = await _checkedFile(_root, 'draft-$slot.json');
      if (!await file.exists()) continue;
      try {
        final builder = BytesBuilder(copy: false);
        await for (final part in file.openRead()) {
          if (builder.length + part.length > _physicalLimit) {
            throw const FormatException('Draft exceeds physical limit');
          }
          builder.add(part);
        }
        final bytes = builder.takeBytes();
        final slotIndex = slot;
        final snapshot = await Isolate.run(() => _decode(bytes, slotIndex));
        if (best == null || snapshot.sequence > best.sequence) best = snapshot;
      } on FormatException {
        damaged = true;
      } on TypeError {
        damaged = true;
      } on ArgumentError {
        damaged = true;
      }
    }
    if (damaged && (!allowPrevious || best == null)) {
      throw const ImportDraftDamaged();
    }
    return best ?? (sequence: 0, draft: null);
  }

  static ImportCheckpoint _decode(List<int> bytes, int slot) {
    final text = utf8.decode(bytes);
    _limitNesting(text, 3);
    final map = (jsonDecode(text) as Map).cast<String, Object?>();
    if (map['version'] != _version) {
      throw const FormatException('Draft version');
    }
    final seq = map['sequence'] as int;
    final payload = map['payload'] as String;
    if (seq <= 0 ||
        seq % 2 != slot ||
        utf8.encode(payload).length > ImportLimits.draftBytes ||
        _digest(seq, payload) != map['digest']) {
      throw const FormatException('Draft integrity check');
    }
    _limitNesting(payload, 12);
    final decoded = jsonDecode(payload);
    return (
      sequence: seq,
      draft: decoded == null
          ? null
          : ImportDraft.fromRecord((decoded as Map).cast<String, Object?>()),
    );
  }

  // Strings may contain escaped quotes or braces. Those do not affect the bound.
  static void _limitNesting(String source, int limit) {
    var depth = 0;
    var quoted = false;
    var escaped = false;
    for (final unit in source.codeUnits) {
      if (escaped) {
        escaped = false;
      } else if (quoted) {
        if (unit == 92) escaped = true;
        if (unit == 34) quoted = false;
      } else if (unit == 34) {
        quoted = true;
      } else if (unit == 123 || unit == 91) {
        if (++depth > limit) throw const FormatException('Draft nesting limit');
      } else if (unit == 125 || unit == 93) {
        if (--depth < 0) throw const FormatException('Draft nesting');
      }
    }
  }

  static String _digest(int sequence, String payload) =>
      sha256.convert(utf8.encode('$_version:$sequence:$payload')).toString();

  Future<ImportCheckpoint> write(
    ImportCheckpoint previous,
    ImportDraft? draft, {
    void Function()? requireAccess,
  }) async {
    requireAccess?.call();
    final sequence = previous.sequence + 1;
    final snapshot = await Isolate.run(() {
      final body = jsonEncode(draft?.toRecord());
      if (utf8.encode(body).length > ImportLimits.draftBytes) {
        throw const FormatException('Draft checkpoint exceeds byte limit');
      }
      final encoded = jsonEncode({
        'version': _version,
        'sequence': sequence,
        'payload': body,
        'digest': _digest(sequence, body),
      });
      if (utf8.encode(encoded).length > _physicalLimit) {
        throw const FormatException('Draft checkpoint exceeds physical limit');
      }
      return encoded;
    });
    final staged = await _checkedFile(_root, 'draft.tmp');
    final active = await _checkedFile(_root, 'draft-${sequence % 2}.json');
    requireAccess?.call();
    await staged.writeAsString(snapshot, flush: true);
    requireAccess?.call();
    await staged.rename(active.path);
    return (sequence: sequence, draft: draft);
  }

  Future<void> pruneAfterDiscard(ImportCheckpoint checkpoint) async {
    final previous = await _checkedFile(
      _root,
      'draft-${(checkpoint.sequence - 1) % 2}.json',
    );
    if (await previous.exists()) await previous.delete();
    final staged = await _checkedFile(_root, 'draft.tmp');
    if (await staged.exists()) await staged.delete();
  }

  /// Used only after an explicit decision to discard an unreadable draft.
  Future<void> discardDamaged({void Function()? requireAccess}) async {
    final files = [
      await _checkedFile(_root, 'draft-0.json'),
      await _checkedFile(_root, 'draft-1.json'),
      await _checkedFile(_root, 'draft.tmp'),
    ];
    requireAccess?.call();
    for (final file in files) {
      if (await file.exists()) await file.delete();
    }
  }
}
