import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/data/migration_gate.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/domain/smart_import/import_document.dart';
import 'package:life_manager/domain/smart_import/todorbit_v1.dart';
import 'package:path/path.dart' as path;
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../tools/smart_import/fixtures.dart';
import 'support/sqlite_snapshot.dart';

void main() {
  test(
    'schema-29 synthetic profile gains the local receipt table only',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'todorbit-import-migration-',
      );
      addTearDown(() => root.delete(recursive: true));
      final file = File(path.join(root.path, 'workspace.sqlite'));
      final initial = await AppDatabase.open(file);
      try {
        final repo = LifeRepository(initial);
        final content = ImportContent(
          decodeTodorbit(courseFixture(items: 25, seed: 42).bytes),
        );
        final review = await repo.reviewImport(content);
        expect(review.canApply, isTrue);
        await repo.commitConfirmedImport(
          'seed-fixture',
          review.digest,
          content,
        );
        await repo.addEvent(
          EventDraft(
            title: 'Existing class',
            startsAt: DateTime.utc(2099, 3, 15, 9),
            endsAt: DateTime.utc(2099, 3, 15, 10),
          ),
        );
      } finally {
        await initial.close();
      }

      // Schema 30 adds only this local table and its owned index to schema 29.
      final raw = sqlite.sqlite3.open(file.path);
      try {
        raw.execute('BEGIN');
        raw.execute('DROP TABLE smart_import_receipts');
        raw.execute('PRAGMA user_version=29');
        raw.execute('COMMIT');
      } finally {
        raw.close();
      }
      final baseline = snapshotDatabase(file);
      expect(baseline, isNot(contains('smart_import_receipts')));
      expect(await MigrationGate.olderSchema(file), 29);

      final migrated = await AppDatabase.open(file);
      addTearDown(migrated.close);
      final version = await migrated
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), 30);
      expect(await MigrationGate.olderSchema(file), isNull);
      expect(AppDatabase.syncRecordSchemaVersion, 29);
      final after = snapshotDatabase(file);
      expect(after.remove('smart_import_receipts'), isEmpty);
      expect(after, baseline);
      final index = await migrated
          .customSelect('PRAGMA index_info(smart_import_receipts_source)')
          .getSingle();
      expect(index.read<String>('name'), 'source_digest');
      final repo = LifeRepository(migrated);
      final content = ImportContent(
        decodeTodorbit(importCorpus(42)['minimal']!.bytes),
      );
      final review = await repo.reviewImport(content);
      expect(
        (await repo.commitConfirmedImport(
          'after-upgrade',
          review.digest,
          content,
        )).replayed,
        isFalse,
      );
      expect(
        (await repo.commitConfirmedImport(
          'after-upgrade',
          review.digest,
          content,
        )).replayed,
        isTrue,
      );
      expect(snapshotDatabase(file)['smart_import_receipts'], hasLength(1));
    },
  );
}
