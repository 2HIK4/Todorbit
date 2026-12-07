import 'dart:convert';

import 'package:crypto/crypto.dart';

enum ImportKind {
  category,
  project,
  task,
  checklist,
  checklistItem,
  event,
  session,
}

enum ImportSeverity { error, warning, info }

enum ImportFieldPresence {
  missing,
  explicitNull,
  explicitValue,
  defaultValue,
  unsupported,
}

class ImportDiagnostic {
  const ImportDiagnostic(
    this.code,
    this.severity, {
    this.row,
    this.field,
    this.relatedId,
  });

  final String code;
  final ImportSeverity severity;
  final int? row;
  final String? field;
  final String? relatedId;
}

/// Portable within one document. A row never contains a planner object or ID.
class ImportRow {
  ImportRow(this.kind, this.id, Map<String, Object?> fields)
    : fields = _freeze(fields) {
    if (id.length > ImportLimits.textLength) {
      throw const FormatException('Import identifier exceeds internal limits');
    }
  }

  static Map<String, Object?> _freeze(Map<String, Object?> fields) {
    if (fields.length > ImportLimits.fieldsPerRow ||
        fields.keys.any((key) => key.length > ImportLimits.identifierLength)) {
      throw const FormatException('Import row exceeds internal value limits');
    }
    var bytes = 0;
    var references = 0;
    void checkValue(Object? value, int depth) {
      if (depth > 4) {
        throw const FormatException('Import row exceeds nesting limits');
      }
      if (_scalar(value)) {
        bytes += utf8.encode(jsonEncode(value)).length + 1;
        if (bytes > ImportLimits.v2ContentBytes) {
          throw const FormatException(
            'Import row exceeds internal value limits',
          );
        }
        return;
      }
      if (value is List) {
        references += value.length;
        if (references > ImportLimits.v2References) {
          throw const FormatException('Import row exceeds reference limits');
        }
        for (final item in value) {
          checkValue(item, depth + 1);
        }
        return;
      }
      if (value is Map) {
        if (value.length > ImportLimits.fieldsPerRow) {
          throw const FormatException(
            'Import row exceeds internal value limits',
          );
        }
        for (final entry in value.entries) {
          final key = entry.key;
          if (key is! String || key.length > ImportLimits.identifierLength) {
            throw const FormatException('Invalid internal import value');
          }
          checkValue(key, depth + 1);
          checkValue(entry.value, depth + 1);
        }
        return;
      }
      throw const FormatException('Invalid internal import value');
    }

    for (final entry in fields.entries) {
      checkValue(entry.key, 0);
      checkValue(entry.value, 0);
    }
    return Map.unmodifiable({
      for (final entry in fields.entries) entry.key: _freezeNested(entry.value),
    });
  }

  static Object? _freezeNested(Object? value) {
    if (value is List) {
      return List<Object?>.unmodifiable(value.map(_freezeNested));
    }
    if (value is Map) {
      return Map<String, Object?>.unmodifiable({
        for (final entry in value.entries)
          entry.key as String: _freezeNested(entry.value),
      });
    }
    return value;
  }

  final ImportKind kind;
  final String id;
  final Map<String, Object?> fields;

  // The first adapters can retain unsupported scalar values and lists for
  // review. Complex unsupported input can be identified by its field name
  // and a bounded source excerpt. There are no executable values.
  static bool _scalar(Object? value) =>
      value == null ||
      value is bool ||
      value is num && value.isFinite ||
      value is String && value.length <= ImportLimits.textLength;

  Map<String, Object?> toRecord() => {
    'kind': kind.name,
    'id': id,
    'fields': fields,
  };

  factory ImportRow.fromRecord(Map<String, Object?> value) => ImportRow(
    ImportKind.values.byName(value['kind'] as String),
    value['id'] as String,
    (value['fields'] as Map).cast<String, Object?>(),
  );
}

abstract final class ImportLimits {
  static const rows = 250;
  static const v2Rows = 10000;
  static const references = 1000;
  static const v2References = 40000;
  static const identifierLength = 64;
  static const textLength = 16000;
  static const fieldsPerRow = 32;
  static const maxResourceLinksPerItem = 50;
  static const contentBytes = 1024 * 1024;
  static const v2ContentBytes = 8 * 1024 * 1024;
  static const draftBytes = 32 * 1024 * 1024;
  static const undoEntries = 5;
  static const calendarDays = 366;
}

/// The input type and source-specific parsing belong to the concrete adapter.
/// Adapters enforce input byte/token/nesting limits before constructing rows.
abstract interface class ImportSourceAdapter<Input> {
  Future<ImportDocument> read(Input input);
}

class ImportDocument {
  ImportDocument({
    required this.title,
    required Iterable<ImportRow> rows,
    this.protocolVersion = 1,
    this.description,
    this.sourceName,
    this.sourceId,
    this.sourceUrl,
    this.sourceTimeZone,
  }) : rows = List.unmodifiable(
         rows.take(
           (protocolVersion >= 2 ? ImportLimits.v2Rows : ImportLimits.rows) + 1,
         ),
       ) {
    if ((protocolVersion != 1 && protocolVersion != 2) ||
        this.rows.length > maxRows ||
        [
          title,
          description,
          sourceName,
          sourceId,
          sourceUrl,
          sourceTimeZone,
        ].any(
          (value) => value != null && value.length > ImportLimits.textLength,
        )) {
      throw const FormatException('Import document exceeds internal limits');
    }
    // Check inside the loop to bound work even on generated, highly redundant
    // adapter input. The persisted draft uses these same bounded records.
    var bytes = utf8.encode(jsonEncode(_metadata())).length + 10;
    var references = 0;
    for (final row in this.rows) {
      bytes += utf8.encode(jsonEncode(row.toRecord())).length + 1;
      references += row.fields.values.whereType<List>().fold(
        0,
        (int length, list) => length + list.length,
      );
      if (bytes > maxContentBytes || references > maxReferences) {
        throw const FormatException('Import document exceeds internal limits');
      }
    }
  }

  final int protocolVersion;
  final String title;
  final String? description;
  final List<ImportRow> rows;
  final String? sourceName;
  final String? sourceId;
  final String? sourceUrl;
  final String? sourceTimeZone;

  int get maxRows =>
      protocolVersion >= 2 ? ImportLimits.v2Rows : ImportLimits.rows;
  int get maxReferences => protocolVersion >= 2
      ? ImportLimits.v2References
      : ImportLimits.references;
  int get maxContentBytes => protocolVersion >= 2
      ? ImportLimits.v2ContentBytes
      : ImportLimits.contentBytes;

  ImportDocument withRows(Iterable<ImportRow> values) => ImportDocument(
    title: title,
    rows: values,
    protocolVersion: protocolVersion,
    description: description,
    sourceName: sourceName,
    sourceId: sourceId,
    sourceUrl: sourceUrl,
    sourceTimeZone: sourceTimeZone,
  );

  Map<String, Object?> _metadata() => {
    'title': title,
    if (protocolVersion != 1) 'protocolVersion': protocolVersion,
    if (description != null) 'description': description,
    if (sourceName != null) 'sourceName': sourceName,
    if (sourceId != null) 'sourceId': sourceId,
    if (sourceUrl != null) 'sourceUrl': sourceUrl,
    if (sourceTimeZone != null) 'sourceTimeZone': sourceTimeZone,
  };

  Map<String, Object?> toRecord() => {
    ..._metadata(),
    'rows': [for (final row in rows) row.toRecord()],
  };

  factory ImportDocument.fromRecord(Map<String, Object?> value) =>
      ImportDocument(
        title: value['title'] as String,
        protocolVersion: value['protocolVersion'] as int? ?? 1,
        description: value['description'] as String?,
        rows: (value['rows'] as List).map(
          (row) => ImportRow.fromRecord((row as Map).cast<String, Object?>()),
        ),
        sourceName: value['sourceName'] as String?,
        sourceId: value['sourceId'] as String?,
        sourceUrl: value['sourceUrl'] as String?,
        sourceTimeZone: value['sourceTimeZone'] as String?,
      );
}

/// Live destinations can only come from an explicit draft editing command.
class ImportContent {
  ImportContent(
    this.document, {
    Iterable<String> excluded = const [],
    Map<String, String> destinations = const {},
    String? sourceDigest,
  }) : excluded = _freezeExcluded(excluded, document.maxRows),
       destinations = _freezeDestinations(destinations, document.maxRows),
       sourceDigest = sourceDigest ?? importDigest(document.toRecord()) {
    if (this.excluded.length > document.maxRows ||
        this.destinations.length > document.maxRows ||
        [
          ...this.excluded,
          ...this.destinations.keys,
          ...this.destinations.values,
        ].any((value) => value.length > ImportLimits.identifierLength) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(this.sourceDigest)) {
      throw const FormatException('Import selection exceeds internal limits');
    }
  }

  final ImportDocument document;
  final Set<String> excluded;
  final Map<String, String> destinations;
  final String sourceDigest;

  static Set<String> _freezeExcluded(Iterable<String> values, int maxRows) {
    final bounded = values.take(maxRows + 1).toList();
    if (bounded.length > maxRows) {
      throw const FormatException('Import exclusion limit exceeded');
    }
    return Set.unmodifiable(bounded);
  }

  static Map<String, String> _freezeDestinations(
    Map<String, String> values,
    int maxRows,
  ) {
    if (values.length > maxRows) {
      throw const FormatException('Import destination limit exceeded');
    }
    return Map.unmodifiable(values);
  }

  Map<String, Object?> toRecord() => {
    'document': document.toRecord(),
    'sourceDigest': sourceDigest,
    'excluded': excluded.toList()..sort(),
    'destinations': {
      for (final key in destinations.keys.toList()..sort())
        key: destinations[key],
    },
  };

  factory ImportContent.fromRecord(Map<String, Object?> value) => ImportContent(
    ImportDocument.fromRecord(
      (value['document'] as Map).cast<String, Object?>(),
    ),
    excluded: (value['excluded'] as List).cast<String>(),
    destinations: (value['destinations'] as Map).cast<String, String>(),
    sourceDigest: value['sourceDigest'] as String,
  );
}

String importDigest(Object? value) =>
    sha256.convert(utf8.encode(jsonEncode(_canonical(value)))).toString();

Object? _canonical(Object? object) => switch (object) {
  Map<String, Object?> map => {
    for (final key in map.keys.toList()..sort()) key: _canonical(map[key]),
  },
  List values => values.map(_canonical).toList(),
  _ => object,
};

class ImportDayRange {
  ImportDayRange(this.first, this.last) {
    final from = parseImportDay(first);
    final through = parseImportDay(last);
    if (from == null ||
        through == null ||
        through.isBefore(from) ||
        through.difference(from).inDays >= ImportLimits.calendarDays) {
      throw const FormatException('Invalid import calendar range');
    }
  }

  final String first;
  final String last;
}

DateTime? parseImportDay(String value) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return null;
  final date = DateTime.tryParse('${value}T00:00:00Z');
  if (date == null ||
      date.year < 1 ||
      date.toIso8601String().substring(0, 10) != value) {
    return null;
  }
  return DateTime.utc(date.year, date.month, date.day);
}

DateTime? parseImportInstant(String value) {
  final kind = RegExp(
    r'^(\d{4}-\d{2}-\d{2})T([01]\d|2[0-3]):([0-5]\d):([0-5]\d)'
    r'(\.\d{1,6})?(Z|[+-]([01]\d|2[0-3]):[0-5]\d)$',
  ).firstMatch(value);
  if (kind == null ||
      value.endsWith('-00:00') ||
      parseImportDay(kind[1]!) == null) {
    return null;
  }
  final date = DateTime.tryParse(value)?.toUtc();
  return date == null || date.year < 1 || date.year > 9999 ? null : date;
}

bool importIntervalsOverlap(
  DateTime start,
  DateTime end,
  DateTime otherStart,
  DateTime otherEnd,
) => start.isBefore(otherEnd) && end.isAfter(otherStart);
