import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/app_controller.dart';
import 'package:life_manager/app/privacy_manager.dart';
import 'package:life_manager/app/smart_import/smart_import_controller.dart';
import 'package:life_manager/data/app_database.dart';
import 'package:life_manager/data/backup_service.dart';
import 'package:life_manager/data/life_repository.dart';
import 'package:life_manager/data/privacy_store.dart';
import 'package:life_manager/domain/smart_import/import_document.dart';
import 'package:life_manager/features/smart_import/smart_import_host.dart';
import 'package:life_manager/platform/smart_import_files.dart';
import 'package:path/path.dart' as path;

class _TestPrivacy extends PrivacyManager {
  _TestPrivacy(PrivacyStore store) : super(store, const PrivacySettings());

  void setLocked(bool value) {
    locked = value;
    notifyListeners();
  }
}

class _Files extends SmartImportFiles {
  Future<void> Function(MethodCall)? deliver;
  final readStarted = Completer<void>();
  final loaded = Completer<ImportDocument>();
  Object? next = 'test-file';
  int takes = 0;
  int acknowledgements = 0;

  @override
  Future<void> listen(
    Object owner,
    Future<void> Function(MethodCall) handler,
  ) async {
    deliver = handler;
  }

  @override
  void stopListening(Object owner) => deliver = null;

  @override
  Future<Object?> take() async {
    takes++;
    final delivery = next;
    next = null;
    return delivery;
  }

  @override
  Future<ImportDocument> read(Object delivery) {
    if (delivery == 'test-file') {
      readStarted.complete();
      return loaded.future;
    }
    return super.read(delivery);
  }

  @override
  Future<void> acknowledge() async => acknowledgements++;
}

void main() {
  testWidgets(
    'revoked and malformed intake preserve authorization and draft replacement requires confirmation',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final (root, database, privacy, app) = (await tester.runAsync(() async {
        final root = await Directory.systemTemp.createTemp('todorbit-intake-');
        final database = AppDatabase(NativeDatabase.memory());
        final privacy = _TestPrivacy(
          PrivacyStore(File(path.join(root.path, 'privacy.json'))),
        );
        final app = AppController(
          LifeRepository(database),
          backupService: BackupService(
            File(path.join(root.path, 'workspace.sqlite')),
          ),
        );
        return (root, database, privacy, app);
      }))!;
      final files = _Files();
      addTearDown(() async {
        await privacy.shutdown();
        privacy.dispose();
        app.dispose();
        await database.close();
        await root.delete(recursive: true);
      });
      final routes = RouteObserver<ModalRoute<dynamic>>();
      privacy.setLocked(true);
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [routes],
          home: SmartImportHost(
            app: app,
            privacy: privacy,
            routes: routes,
            files: files,
            child: const Scaffold(body: Text('Current profile')),
          ),
        ),
      );
      await tester.pump();
      expect(files.takes, 0);
      privacy.setLocked(false);
      await tester.pump();
      expect(files.takes, 1);
      expect(files.readStarted.isCompleted, isTrue);
      privacy.setLocked(true);
      files.loaded.complete(
        ImportDocument(
          title: 'Delayed import',
          rows: [
            ImportRow(ImportKind.task, 'later', {'title': 'No stale draft'}),
          ],
        ),
      );
      await tester.pump();
      expect(files.acknowledgements, 1);
      privacy.setLocked(false);
      await tester.pumpAndSettle();
      expect(app.smartImport!.current.stage, ImportDraftStage.empty);
      expect(find.text('Delayed import'), findsNothing);
      expect(find.text('Current profile'), findsOneWidget);

      await tester.runAsync(() async {
        files.next = await File(
          'docs/import-protocol/examples/minimal.todorbit',
        ).readAsBytes();
        await files.deliver!(const MethodCall('available'));
        for (var attempt = 0; attempt < 32; attempt++) {
          await tester.pump(const Duration(milliseconds: 100));
          if (find.text('Read chapter one').evaluate().isNotEmpty &&
              find.byType(LinearProgressIndicator).evaluate().isEmpty) {
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
      });
      expect(find.text('Read chapter one'), findsOneWidget);
      expect(app.smartImport!.current.draft!.content.document.title, 'Reading');
      expect(await tester.runAsync(app.repository.tasks), isEmpty);
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Close Smart Import'));
        await tester.pump(const Duration(milliseconds: 400));
        await Future<void>.delayed(const Duration(milliseconds: 30));
        await tester.pump();
      });
      expect(files.acknowledgements, 2);
      final original = app.smartImport!.current.draft!;

      Future<void> deliverAndWait(Uint8List input, Finder visible) async {
        await tester.runAsync(() async {
          files.next = input;
          await files.deliver!(const MethodCall('available'));
          for (var attempt = 0; attempt < 32; attempt++) {
            await tester.pump(const Duration(milliseconds: 100));
            if (visible.evaluate().isNotEmpty &&
                find.byType(LinearProgressIndicator).evaluate().isEmpty) {
              break;
            }
            await Future<void>.delayed(const Duration(milliseconds: 40));
          }
        });
        expect(visible, findsOneWidget);
      }

      final malformed = Uint8List.fromList('{'.codeUnits);
      await deliverAndWait(
        malformed,
        find.textContaining('The JSON is incomplete'),
      );
      expect(files.acknowledgements, 3);
      final recovered = await tester.runAsync(app.smartImport!.recover);
      expect(recovered!.draft!.id, original.id);
      expect(recovered.draft!.revision, original.revision);
      expect(find.text('Start new draft'), findsNothing);

      final incoming = await tester.runAsync(
        File('docs/import-protocol/examples/checklists.todorbit').readAsBytes,
      );
      await deliverAndWait(incoming!, find.text('Keep this draft'));
      expect(app.smartImport!.current.draft!.id, original.id);
      await tester.tap(find.text('Start new draft'));
      await tester.pumpAndSettle();
      expect(find.text('Discard this draft?'), findsOneWidget);
      expect(app.smartImport!.current.draft!.id, original.id);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(app.smartImport!.current.draft!.id, original.id);
      expect(find.text('Read chapter one'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.text('Start new draft'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Discard and start new'));
        for (var attempt = 0; attempt < 32; attempt++) {
          await tester.pump(const Duration(milliseconds: 100));
          if (find.text('Field notes practice').evaluate().isNotEmpty &&
              find.byType(LinearProgressIndicator).evaluate().isEmpty) {
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
      });
      expect(find.text('Field notes practice'), findsOneWidget);
      final replacement = await tester.runAsync(app.smartImport!.recover);
      expect(replacement!.draft!.id, isNot(original.id));
      expect(replacement.draft!.content.document.title, 'Field notes practice');
      expect(await tester.runAsync(app.repository.tasks), isEmpty);
      expect(await tester.runAsync(app.repository.events), isEmpty);
      expect(
        await tester.runAsync(
          () => app.repository.readImportReceipt(original.id),
        ),
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
