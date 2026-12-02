import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/domain/smart_import/import_document.dart';
import 'package:life_manager/domain/smart_import/import_plan.dart';
import 'package:life_manager/domain/smart_import/todorbit_v1.dart';

import '../tools/smart_import/fixtures.dart';

Future<void> verifyFixture(String id, ImportFixture fixture) async {
  final ImportDocument document;
  try {
    // Split input so length checks cover a cumulative stream.
    final mid = fixture.bytes.length ~/ 2;
    document = await const TodorbitV1Adapter().read(
      Stream.fromIterable([
        Uint8List.sublistView(fixture.bytes, 0, mid),
        Uint8List.sublistView(fixture.bytes, mid),
      ]),
    );
  } on TodorbitFileException catch (error) {
    expect(fixture.outcome, 'rejected', reason: id);
    expect(error.problem.name, fixture.diagnostic, reason: id);
    return;
  }
  final plan = ImportValidator.plan(ImportContent(document));
  final outcome = plan.canApply ? 'ready' : 'blocked-draft';
  expect(outcome, fixture.outcome, reason: id);
  if (fixture.diagnostic != null) {
    expect(
      plan.diagnostics.map((issue) => issue.code),
      contains(fixture.diagnostic),
      reason: id,
    );
  }
  if (fixture.measures['items'] case final count?) {
    expect(document.rows, hasLength(count), reason: id);
  }
}

void main() {
  final corpus = importCorpus(42);
  for (final entry in corpus.entries) {
    test('corpus ${entry.key}', () => verifyFixture(entry.key, entry.value));
  }

  test('course generation has stable bytes, seeds and counts', () {
    final first = courseFixture(items: 100, seed: 42);
    expect(first.bytes, courseFixture(items: 100, seed: 42).bytes);
    expect(first.bytes, isNot(courseFixture(items: 100, seed: 43).bytes));
    final payload =
        jsonDecode(utf8.decode(first.bytes)) as Map<String, dynamic>;
    expect(
      payload.values.whereType<List>().fold(
        0,
        (sum, group) => sum + group.length,
      ),
      100,
    );
  });

  test('a wrong expectation fails the assertion harness', () async {
    await expectLater(
      verifyFixture('negative-control', (
        bytes: corpus['minimal']!.bytes,
        outcome: 'rejected',
        diagnostic: 'version',
        measures: const {},
      )),
      throwsA(isA<TestFailure>()),
    );
  });

  test('mixed timed content preserves a civil deadline', () async {
    final document = await const TodorbitV1Adapter().read(
      Stream.value(corpus['mixed']!.bytes),
    );
    final row = document.rows.firstWhere((row) => row.id == 'lesson');
    expect(row.fields['deadline'], '2099-03-17');
    final plan = ImportValidator.plan(ImportContent(document));
    expect(plan.canApply, isTrue);
    expect(
      document.rows.map((row) => row.kind),
      containsAll([ImportKind.event, ImportKind.session]),
    );
  });
}
