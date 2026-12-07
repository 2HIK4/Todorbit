import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/domain/models.dart';
import 'package:life_manager/domain/smart_import/import_document.dart';
import 'package:life_manager/domain/smart_import/import_plan.dart';
import 'package:life_manager/domain/smart_import/todorbit_v1.dart';
import 'package:path/path.dart' as path;

const _examples = 'docs/import-protocol/examples';
const _schema = 'docs/import-protocol/schemas/todorbit-import-v1.schema.json';

ImportDocument _decode(String text) =>
    decodeTodorbit(Uint8List.fromList(utf8.encode(text)));

Matcher _problem(TodorbitFileProblem problem) => throwsA(
  isA<TodorbitFileException>().having(
    (error) => error.problem,
    'problem',
    problem,
  ),
);

void main() {
  test(
    'v1 schema uses the production collections, fields, and required inventory',
    () {
      final schema =
          jsonDecode(File(_schema).readAsStringSync()) as Map<String, dynamic>;
      final properties = schema['properties'] as Map<String, dynamic>;
      final definitions = schema[r'$defs'] as Map<String, dynamic>;
      expect(properties['format']['const'], todorbitImportFormat);
      expect(properties['version']['const'], todorbitImportVersion);
      for (final entry in todorbitCollections.entries) {
        final kind = entry.value;
        final collection = properties[entry.key] as Map<String, dynamic>;
        expect(collection['maxItems'], ImportLimits.rows);
        expect(collection['items'][r'$ref'], '#/\$defs/${kind.name}');
        final definition = definitions[kind.name] as Map<String, dynamic>;
        expect(definition['additionalProperties'], isFalse);
        expect(
          (definition['properties'] as Map).keys,
          unorderedEquals(['id', ...ImportValidator.supportedFields[kind]!]),
        );
        expect(
          definition['required'],
          unorderedEquals(['id', ...ImportValidator.requiredFields[kind]!]),
        );
      }
      expect(
        definitions['task']['properties']['status']['enum'],
        TaskStatus.values.map((status) => status.name),
      );
    },
  );

  test(
    'all eight public examples are admitted and form locally valid drafts',
    () async {
      final examples = Directory(_examples)
          .listSync()
          .whereType<File>()
          .toList();
      expect(examples, hasLength(9));
      for (final example in examples) {
        final document = await const TodorbitV1Adapter().read(
          example.openRead(),
        );
        final plan = ImportValidator.plan(ImportContent(document));
        expect(plan.canApply, isTrue, reason: path.basename(example.path));
      }
      final unicode = _decode(
        File(path.join(_examples, 'unicode.todorbit')).readAsStringSync(),
      );
      expect(unicode.rows.single.fields['notes'], contains('\u{1f4d6}'));
    },
  );

  test('bounded scanner rejects tricky malformed and ambiguous JSON', () {
    expect(
      () => decodeTodorbit(Uint8List.fromList([0xc0, 0x80])),
      _problem(TodorbitFileProblem.encoding),
    );
    expect(() => _decode('{"format":'), _problem(TodorbitFileProblem.json));
    expect(
      () => _decode(r'{"version":1,"\u0076ersion":2}'),
      _problem(TodorbitFileProblem.duplicateKey),
    );
    expect(
      () => _decode(r'{"tasks":[{"i\u0064":"first","id":"second"}]}'),
      _problem(TodorbitFileProblem.duplicateKey),
    );
    expect(
      () => _decode('${'[' * 10}0${']' * 10}'),
      _problem(TodorbitFileProblem.limit),
    );
    expect(
      () => _decode('[${'0,' * 300000}0]'),
      _problem(TodorbitFileProblem.limit),
    );
    expect(
      () => _decode(
        r'{"format":"todorbit-import","version":1,"title":"\ud800","tasks":[{"id":"a","title":"A"}]}',
      ),
      _problem(TodorbitFileProblem.encoding),
    );
    expect(
      () => _decode('{"format":"not-an-import","version":1}'),
      _problem(TodorbitFileProblem.format),
    );
    expect(
      () => _decode('{"format":"todorbit-import","version":3}'),
      _problem(TodorbitFileProblem.version),
    );
    expect(
      () => _decode(
        r'{"format":"todorbit-import","version":1,"title":"T","events":[{"id":"a","allDay":true}]}',
      ),
      _problem(TodorbitFileProblem.unsupportedField),
    );
  });

  test(
    'caps the byte stream, total rows, and direct plus dependency references',
    () async {
      await expectLater(
        const TodorbitV1Adapter().read(
          Stream.fromIterable([
            Uint8List(ImportLimits.v2ContentBytes),
            [0],
          ]),
        ),
        _problem(TodorbitFileProblem.limit),
      );
      const header = {
        'format': 'todorbit-import',
        'version': 1,
        'title': 'Boundary',
      };
      expect(
        () => _decode(
          jsonEncode({
            ...header,
            'tasks': List.generate(
              251,
              (i) => {'id': 'task$i', 'title': 'Task'},
            ),
          }),
        ),
        _problem(TodorbitFileProblem.limit),
      );
      expect(
        () => _decode(
          jsonEncode({
            ...header,
            'tasks': [
              {
                'id': 'task',
                'parentId': 'first',
                'dependsOn': List.generate(1000, (i) => 'reference$i'),
              },
            ],
          }),
        ),
        _problem(TodorbitFileProblem.limit),
      );
    },
  );

  test('one BOM is supported and repairable row issues reach the plan', () {
    final document = _decode(
      '\ufeff'
      '{"format":"todorbit-import","version":1,"title":"Example","tasks":['
      '{"id":"first","deadline":"2099-02-30","dependsOn":["missing"]},'
      '{"id":"first","title":null}]}',
    );
    final plan = ImportValidator.plan(ImportContent(document));
    expect(plan.canApply, isFalse);
    expect(
      plan.diagnostics.map((issue) => issue.code),
      containsAll([
        'id.duplicate',
        'field.invalid',
        'field.required',
        'field.explicit_null',
        'reference.unavailable',
      ]),
    );
  });
}
