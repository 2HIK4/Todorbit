import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as sqlite;

/// Captures table contents independent of row order. Use on disposable data
/// in assertions. Never serialize the result into a TDAT receipt.
Map<String, List<String>> snapshotDatabase(File file) {
  final db = sqlite.sqlite3.open(file.path, mode: sqlite.OpenMode.readOnly);
  String quote(String name) => '"${name.replaceAll('"', '""')}"';
  try {
    db.execute('BEGIN');
    return {
      for (final row in db.select(
        "SELECT name FROM sqlite_schema WHERE type='table' ORDER BY name",
      ))
        row['name'] as String:
            db
                .select('SELECT * FROM ${quote(row['name'] as String)}')
                .map((value) => jsonEncode(value.values.toList()))
                .toList()
              ..sort(),
    };
  } finally {
    db.close();
  }
}
