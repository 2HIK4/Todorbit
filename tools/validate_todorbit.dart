import 'dart:io';

import 'package:life_manager/domain/smart_import/import_document.dart';
import 'package:life_manager/domain/smart_import/import_plan.dart';
import 'package:life_manager/domain/smart_import/todorbit_v1.dart';
import 'package:path/path.dart' as path;

Future<void> main(List<String> args) async {
  const usage =
      'Usage: dart run tools/validate_todorbit.dart FILE.todorbit ...';
  if (args.length == 1 && (args.single == '--help' || args.single == '-h')) {
    stdout.writeln(usage);
    return;
  }
  if (args.isEmpty) {
    stderr.writeln(usage);
    exitCode = 64;
    return;
  }
  for (final (index, file) in args.indexed) {
    final label = 'File ${index + 1}';
    try {
      if (path.extension(file).toLowerCase() != todorbitImportExtension) {
        throw const TodorbitFileException(TodorbitFileProblem.extension);
      }
      final document = await const TodorbitV1Adapter().read(
        File(file).openRead(),
      );
      final plan = ImportValidator.plan(ImportContent(document));
      for (final diagnostic in plan.diagnostics) {
        stderr.writeln(
          '$label ${diagnostic.severity.name}: ${diagnostic.code}'
          '${diagnostic.row == null ? '' : ' (item ${diagnostic.row! + 1})'}',
        );
      }
      if (plan.canApply) {
        stdout.writeln(
          '$label: valid v${document.protocolVersion} draft (${document.rows.length} items)',
        );
      } else {
        exitCode = 65;
      }
    } on TodorbitFileException catch (error) {
      stderr.writeln(
        '$label: ${error.problem.name}'
        '${error.row == null ? '' : ' (item ${error.row})'}',
      );
      exitCode = 65;
    } on FileSystemException {
      stderr.writeln('$label: unreadable');
      exitCode = 66;
    }
  }
}
