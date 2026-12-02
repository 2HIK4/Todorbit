import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

import 'fixtures.dart';

Future<void> main(List<String> args) async {
  if (args.length < 3 || args.length > 4) {
    stderr.writeln('Usage: generate.dart CASE OUTPUT_PARENT SEED [ITEMS]');
    exitCode = 64;
    return;
  }
  try {
    final seed = int.parse(args[2]);
    final items = args.length == 4 ? int.parse(args[3]) : null;
    final fixture = selectImportFixture(args[0], seed, items);
    final parent = await Directory(args[1]).create(recursive: true);
    final directory = await parent.createTemp('import-');
    final file = File(path.join(directory.path, '${args[0]}.todorbit'));
    await file.writeAsBytes(fixture.bytes, flush: true);
    stdout.writeln(
      jsonEncode({
        'Fixture': args[0],
        'Path': file.absolute.path,
        'Seed': seed,
        'ProtocolVersion': 1,
        'Bytes': fixture.bytes.length,
        'Sha256': sha256.convert(fixture.bytes).toString(),
        'ExpectedOutcome': fixture.outcome,
        'ExpectedDiagnostic': fixture.diagnostic,
        'Measures': fixture.measures,
      }),
    );
  } on ArgumentError catch (error) {
    stderr.writeln(error.message);
    exitCode = 64;
  } on FormatException {
    stderr.writeln('SEED and ITEMS must be integers');
    exitCode = 64;
  }
}
