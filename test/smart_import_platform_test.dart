import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/domain/smart_import/todorbit_v1.dart';
import 'package:life_manager/platform/smart_import_files.dart';
import 'package:path/path.dart' as path;

import '../tools/smart_import/fixtures.dart';

Matcher _problem(TodorbitFileProblem problem) => throwsA(
  isA<TodorbitFileException>().having(
    (error) => error.problem,
    'problem',
    problem,
  ),
);

void main() {
  const files = SmartImportFiles();

  test('default compile leaves Smart Import off', () {
    expect(smartImportEnabled, isFalse);
  });

  test(
    'Android channel bytes reach v1 parsing with no filesystem path',
    () async {
      final corpus = importCorpus(42);
      expect(
        (await files.read(corpus['minimal']!.bytes)).rows.single.id,
        'lesson',
      );
      await expectLater(
        files.read(corpus['invalid-utf8']!.bytes),
        _problem(TodorbitFileProblem.encoding),
      );
      await expectLater(
        files.read(Uint8List(1024 * 1024 + 1)),
        _problem(TodorbitFileProblem.limit),
      );
    },
  );

  test(
    'Windows path policy rejects misleading extensions and remote-shaped paths',
    () async {
      await expectLater(
        files.read(r'C:\file.todorbit.exe'),
        _problem(TodorbitFileProblem.extension),
      );
      await expectLater(
        files.read(r'\\server\share\file.todorbit'),
        _problem(TodorbitFileProblem.unavailable),
      );
      await expectLater(
        files.read(r'C:\file.todorbit:hidden.todorbit'),
        _problem(TodorbitFileProblem.unavailable),
      );
    },
  );

  test('a Unicode file with the supported extension is read, missing files are rejected', () async {
    final root = await Directory.systemTemp.createTemp('todorbit-file-policy-');
    addTearDown(() => root.delete(recursive: true));
    final incoming = File(path.join(root.path, 'Méthodes 日本.TODORBIT'));
    await incoming.writeAsBytes(importCorpus(42)['minimal']!.bytes);
    expect((await files.read(incoming.path)).rows.single.id, 'lesson');
    await incoming.delete();
    await expectLater(
      files.read(incoming.path),
      _problem(TodorbitFileProblem.unavailable),
    );
  }, skip: !Platform.isWindows);

  test(
    'configured Android alias and Windows opt-in cite the production protocol',
    () {
      final android = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      final installer = File('installer/life_manager.iss').readAsStringSync();
      final win = File('tools/build-windows-release.ps1').readAsStringSync();
      final androidBuild = File('tools/build-android.ps1').readAsStringSync();
      final alias = RegExp(r'<activity-alias[\s\S]*?</activity-alias>')
          .allMatches(android)
          .map((m) => m.group(0)!)
          .singleWhere((value) => value.contains('.SmartImportOpen'));
      expect(alias, contains('android:targetActivity=".MainActivity"'));
      expect(alias, contains(r'android:enabled="${smartImportEnabled}"'));
      expect(alias, contains('android:scheme="content"'));
      expect(alias, contains('android:mimeType="$todorbitImportMime"'));
      const define = 'TODORBIT_SMART_IMPORT_ENABLED=true';
      expect(gradle, contains('smartImportDefine == "$define"'));
      expect(win, contains('--dart-define=$define'));
      expect(androidBuild, contains('--dart-define=$define'));

      final guarded = installer
          .split('#ifdef SmartImportEnabled')
          .last
          .split('#endif')
          .first;
      final variants = guarded.split('#else');
      expect(variants, hasLength(2));
      expect(variants.first, contains('OpenWithProgids'));
      expect(variants.first, contains(todorbitImportExtension));
      expect(variants.first, contains('--import-file'));
      expect(variants.last, isNot(contains('--import-file')));
      expect(variants.last, contains('Flags: deletevalue'));

      final validator = jsonDecode(
        File('docs/import-protocol/schemas/todorbit-import-v1.schema.json')
            .readAsStringSync(),
      ) as Map;
      expect(validator['properties']['format']['const'], todorbitImportFormat);
    },
  );
}
