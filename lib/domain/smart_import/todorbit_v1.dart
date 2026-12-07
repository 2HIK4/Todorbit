import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'import_document.dart';
import 'import_plan.dart';

const todorbitImportFormat = 'todorbit-import';
const todorbitImportVersion = 1;
const todorbitImportLatestVersion = 2;
const todorbitImportSupportedVersions = {1, 2};
const todorbitImportMime = 'application/vnd.todorbit.import+json';
const todorbitImportExtension = '.todorbit';

const todorbitCollections = {
  'categories': ImportKind.category,
  'projects': ImportKind.project,
  'tasks': ImportKind.task,
  'checklists': ImportKind.checklist,
  'checklistItems': ImportKind.checklistItem,
  'events': ImportKind.event,
  'sessions': ImportKind.session,
};

enum TodorbitFileProblem {
  extension,
  encoding,
  json,
  duplicateKey,
  limit,
  format,
  version,
  structure,
  unsupportedField,
  empty,
  unavailable,
  multiple,
  interrupted,
}

/// Safe to report without echoing input, filenames, or parser exceptions.
class TodorbitFileException implements Exception {
  const TodorbitFileException(this.problem, {this.row});
  final TodorbitFileProblem problem;
  final int? row;
}

/// Supplies data from a selected file or an Android content stream.
class TodorbitV1Adapter implements ImportSourceAdapter<Stream<List<int>>> {
  const TodorbitV1Adapter();

  @override
  Future<ImportDocument> read(Stream<List<int>> input) async {
    final buffer = BytesBuilder(copy: false);
    await for (final bytes in input) {
      if (bytes.length > ImportLimits.v2ContentBytes - buffer.length) {
        throw const TodorbitFileException(TodorbitFileProblem.limit);
      }
      buffer.add(bytes);
    }
    final bytes = buffer.takeBytes();
    return Isolate.run(() => decodeTodorbit(bytes));
  }
}

ImportDocument decodeTodorbit(Uint8List bytes) {
  if (bytes.length > ImportLimits.v2ContentBytes) {
    throw const TodorbitFileException(TodorbitFileProblem.limit);
  }
  final String text;
  try {
    // One leading UTF-8 BOM is consumed by the strict UTF-8 decoder.
    text = utf8.decode(bytes);
  } on FormatException {
    throw const TodorbitFileException(TodorbitFileProblem.encoding);
  }
  final Object? decoded;
  try {
    _JsonAdmission(text).scan();
    decoded = jsonDecode(text);
  } on FormatException {
    throw const TodorbitFileException(TodorbitFileProblem.json);
  }

  final envelope = _object(decoded);
  if (envelope['format'] != todorbitImportFormat) {
    throw const TodorbitFileException(TodorbitFileProblem.format);
  }
  final version = envelope['version'];
  if (version is! int || !todorbitImportSupportedVersions.contains(version)) {
    throw const TodorbitFileException(TodorbitFileProblem.version);
  }
  final maxBytes = version >= 2
      ? ImportLimits.v2ContentBytes
      : ImportLimits.contentBytes;
  if (bytes.length > maxBytes) {
    throw const TodorbitFileException(TodorbitFileProblem.limit);
  }
  final maxRows = version >= 2 ? ImportLimits.v2Rows : ImportLimits.rows;
  final maxReferences = version >= 2
      ? ImportLimits.v2References
      : ImportLimits.references;
  _checkKeys(envelope, {
    'format',
    'version',
    'title',
    'description',
    'source',
    ...todorbitCollections.keys,
  });
  final title = _text(envelope['title']);
  final source = envelope.containsKey('source')
      ? _object(envelope['source'])
      : const <String, Object?>{};
  _checkKeys(source, const {'name', 'id', 'url', 'timeZone'});

  final rows = <ImportRow>[];
  var referenceCount = 0;
  for (final collection in todorbitCollections.entries) {
    if (!envelope.containsKey(collection.key)) continue;
    final group = envelope[collection.key];
    if (group is! List) {
      throw const TodorbitFileException(TodorbitFileProblem.structure);
    }
    if (group.length > maxRows - rows.length) {
      throw const TodorbitFileException(TodorbitFileProblem.limit);
    }
    for (final value in group) {
      final index = rows.length + 1;
      final item = _object(value, row: index);
      final kind = collection.value;
      final fields = ImportValidator.supportedFieldsFor(kind, version: version);
      _checkKeys(item, {'id', ...fields}, row: index);
      final id = _text(item['id'], row: index);
      if (id.length > ImportLimits.identifierLength) {
        throw TodorbitFileException(TodorbitFileProblem.limit, row: index);
      }
      for (final entry in item.entries) {
        if (entry.key == 'id') continue;
        final val = entry.value;
        if (const {
          'categoryId',
          'projectId',
          'parentId',
          'taskId',
          'groupId',
        }.contains(entry.key)) {
          referenceCount++;
        }
        if (val is List && entry.key == 'dependsOn') {
          referenceCount += val.length;
          for (final depId in val) {
            _checkScalar(depId, row: index);
          }
        } else if (version >= 2 &&
            (entry.key == 'resources' || entry.key == 'recurrence')) {
          _checkStructured(val, row: index, depth: 0);
        } else {
          _checkScalar(val, row: index);
        }
        if (referenceCount > maxReferences) {
          throw TodorbitFileException(TodorbitFileProblem.limit, row: index);
        }
      }
      rows.add(ImportRow(kind, id, Map.of(item)..remove('id')));
    }
  }
  if (!rows.any(
    (row) => row.kind == ImportKind.task || row.kind == ImportKind.event,
  )) {
    throw const TodorbitFileException(TodorbitFileProblem.empty);
  }
  try {
    return ImportDocument(
      title: title,
      protocolVersion: version,
      description: _optionalText(envelope, 'description'),
      sourceName: _optionalText(source, 'name'),
      sourceId: _optionalText(source, 'id'),
      sourceUrl: _optionalText(source, 'url'),
      sourceTimeZone: _optionalText(source, 'timeZone'),
      rows: rows,
    );
  } on FormatException {
    throw const TodorbitFileException(TodorbitFileProblem.limit);
  }
}

Map<String, Object?> _object(Object? value, {int? row}) {
  if (value is Map<String, Object?>) return value;
  throw TodorbitFileException(TodorbitFileProblem.structure, row: row);
}

void _checkKeys(Map<String, Object?> map, Set<String> allowed, {int? row}) {
  if (map.keys.any((key) => !allowed.contains(key))) {
    throw TodorbitFileException(TodorbitFileProblem.unsupportedField, row: row);
  }
}

String? _optionalText(Map<String, Object?> map, String key) =>
    map.containsKey(key) ? _text(map[key]) : null;

String _text(Object? value, {int? row}) {
  if (value is! String) {
    throw TodorbitFileException(TodorbitFileProblem.structure, row: row);
  }
  if (value.length > ImportLimits.textLength) {
    throw TodorbitFileException(TodorbitFileProblem.limit, row: row);
  }
  for (final rune in value.runes) {
    if ((rune < 0x20 && rune != 9 && rune != 10 && rune != 13) ||
        (rune >= 0xd800 && rune <= 0xdfff)) {
      throw TodorbitFileException(TodorbitFileProblem.encoding, row: row);
    }
  }
  return value;
}

void _checkScalar(Object? value, {required int row}) {
  if (value is String) {
    _text(value, row: row);
  } else if (value != null &&
      value is! bool &&
      !(value is num && value.isFinite)) {
    throw TodorbitFileException(TodorbitFileProblem.structure, row: row);
  }
}

void _checkStructured(Object? value, {required int row, required int depth}) {
  if (depth > 4) {
    throw TodorbitFileException(TodorbitFileProblem.limit, row: row);
  }
  if (value is List) {
    if (value.length > ImportLimits.maxResourceLinksPerItem) {
      throw TodorbitFileException(TodorbitFileProblem.limit, row: row);
    }
    for (final item in value) {
      _checkStructured(item, row: row, depth: depth + 1);
    }
    return;
  }
  if (value is Map) {
    if (value.length > ImportLimits.fieldsPerRow) {
      throw TodorbitFileException(TodorbitFileProblem.limit, row: row);
    }
    for (final entry in value.entries) {
      _text(entry.key, row: row);
      _checkStructured(entry.value, row: row, depth: depth + 1);
    }
    return;
  }
  _checkScalar(value, row: row);
}

/// Dart's JSON decoder validates grammar but overwrites repeated object keys.
/// Scan the bounded source before creating maps, including escaped aliases of
/// keys. Leave number and literal grammar to the standard decoder.
class _JsonAdmission {
  _JsonAdmission(this.text);
  final String text;
  int _offset = 0;
  int _tokens = 0;
  static const _maximumDepth = 10;
  static const _maximumTokens = 300000;

  int get _current => _offset < text.length ? text.codeUnitAt(_offset) : -1;

  void _whitespace() {
    while (const {9, 10, 13, 32}.contains(_current)) {
      _offset++;
    }
  }

  void _expect(int character) {
    if (_current != character) throw const FormatException();
    _offset++;
  }

  void scan() {
    _value(1);
    _whitespace();
    if (_current != -1) throw const FormatException();
  }

  void _value(int depth) {
    if (++_tokens > _maximumTokens || depth > _maximumDepth) {
      throw const TodorbitFileException(TodorbitFileProblem.limit);
    }
    _whitespace();
    switch (_current) {
      case 123: // {
        _offset++;
        _collection(depth, 125, keys: <String>{});
      case 91: // [
        _offset++;
        _collection(depth, 93);
      case 34: // "
        _string();
      default:
        final start = _offset;
        while (_current >= 0 &&
            !const {9, 10, 13, 32, 44, 93, 125}.contains(_current)) {
          _offset++;
        }
        if (start == _offset) throw const FormatException();
    }
  }

  void _collection(int depth, int end, {Set<String>? keys}) {
    _whitespace();
    if (_current != end) {
      while (true) {
        if (keys != null) {
          final start = _offset;
          _string();
          final key = jsonDecode(text.substring(start, _offset)) as String;
          if (!keys.add(key)) {
            throw const TodorbitFileException(TodorbitFileProblem.duplicateKey);
          }
          _whitespace();
          _expect(58);
        }
        _value(depth + 1);
        _whitespace();
        if (_current != 44) break;
        _offset++;
        _whitespace();
      }
    }
    _expect(end);
  }

  void _string() {
    _expect(34);
    while (_current >= 0) {
      final code = _current;
      _offset++;
      if (code == 34) return;
      if (code == 92 && _current >= 0) _offset++;
    }
    throw const FormatException();
  }
}
