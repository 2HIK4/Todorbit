import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as hashes;
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/update_controller.dart';
import 'package:life_manager/data/resumable_update_download.dart';
import 'package:life_manager/data/signed_update_feed.dart';
import 'package:life_manager/data/software_update_service.dart';
import 'package:life_manager/features/settings/update_panel.dart';

class _LoopbackHttp extends HttpOverrides {}

Future<void> _withLoopback(Future<void> Function() body) =>
    HttpOverrides.runWithHttpOverrides(body, _LoopbackHttp());

void _networkTest(String name, Future<void> Function() body) =>
    test(name, () => _withLoopback(body));

void main() {
  late Directory root;
  late HttpServer server;
  late KeyPair key;
  late List<int> publicKey;
  late List<int> envelope;
  late Uri origin;
  final bytes = utf8.encode('Synthetic app package payload');
  const revision = '3434343434343434343434343434343434343434';
  var downloads = 0;
  var tamper = false;
  var offline = false;
  var rejectRange = false;
  final ranges = <String?>[];

  String timestamp(DateTime value) => DateTime.utc(
    value.year,
    value.month,
    value.day,
    value.hour,
    value.minute,
    value.second,
  ).toIso8601String();

  Map<String, Object> release({
    int build = 2,
    String version = '1.0.0-dev.2',
    String target = 'windowsPortable',
    Uri? url,
  }) => {
    'version': version,
    'build': build,
    'notes': 'Synthetic release notes.',
    'commit': revision,
    'packages': [
      {
        'target': target,
        'url': (url ?? origin.resolve('fixture.zip')).toString(),
        'size': bytes.length,
        'sha256': hashes.sha256.convert(bytes).toString(),
      },
    ],
  };

  Future<List<int>> sign({
    int sequence = 1,
    String track = 'dev',
    Object? candidate,
    Duration validity = const Duration(days: 1),
  }) async {
    final now = DateTime.now().toUtc().subtract(const Duration(minutes: 1));
    final payload = utf8.encode(
      jsonEncode({
        'schema': 1,
        'track': track,
        'sequence': sequence,
        'identity': track == 'dev'
            ? 'io.github.hik4.todorbit.dev'
            : 'io.github.hik4.todorbit',
        'issued': timestamp(now),
        'expires': timestamp(now.add(validity)),
        'release': candidate,
      }),
    );
    final signed = await Ed25519().sign(payload, keyPair: key);
    return utf8.encode(
      jsonEncode({
        'payload': base64Encode(payload),
        'signature': base64Encode(signed.bytes),
      }),
    );
  }

  SignedUpdateFeed openFeed() => SignedUpdateFeed(
    endpoint: origin.resolve('feed.json'),
    track: UpdateTrack.dev,
    publicKey: publicKey,
    client: HttpOverrides.runWithHttpOverrides(HttpClient.new, _LoopbackHttp()),
    cache: File('${root.path}/feed-cache.json'),
  );

  setUp(() async {
    root = await Directory.systemTemp.createTemp(
      'todorbit-signed-update-test-',
    );
    key = await Ed25519().newKeyPair();
    publicKey = (await key.extractPublicKey() as SimplePublicKey).bytes;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    origin = Uri.parse('http://127.0.0.1:${server.port}/');
    downloads = 0;
    tamper = false;
    offline = false;
    rejectRange = false;
    ranges.clear();
    envelope = await sign(candidate: release());
    server.listen((request) async {
      if (offline) {
        request.response.statusCode = 503;
      } else if (request.uri.path == '/feed.json') {
        request.response.add(envelope);
      } else {
        downloads++;
        final range = request.headers.value(HttpHeaders.rangeHeader);
        ranges.add(range);
        if (rejectRange && range != null) {
          request.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        } else {
          request.response.add(tamper ? List.filled(bytes.length, 5) : bytes);
        }
      }
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await root.delete(recursive: true);
  });

  _networkTest(
    'signature authenticates exact bytes and the application identity',
    () async {
      final feed = openFeed();
      addTearDown(feed.close);
      expect((await feed.refresh()).release!.build, 2);
      final decoded = jsonDecode(utf8.decode(envelope)) as Map<String, dynamic>;
      decoded['payload'] = base64Encode(utf8.encode('{}'));
      await expectLater(
        feed.verify(utf8.encode(jsonEncode(decoded))),
        throwsFormatException,
      );
      final differentTrack = await sign(track: 'public', candidate: release());
      await expectLater(feed.verify(differentTrack), throwsFormatException);
      await expectLater(
        feed.verify(
          await sign(
            candidate: release(url: Uri.parse('http://192.0.2.2/fixture.zip')),
          ),
        ),
        throwsFormatException,
      );
      await expectLater(
        feed.verify(await sign(candidate: release(version: '1.0.a'))),
        throwsFormatException,
      );
    },
  );

  _networkTest(
    'a signed public beta is eligible and Dev packages are rejected',
    () async {
      final endpoint = Uri.https('fixture.invalid', '/feed.json');
      final feed = SignedUpdateFeed(
        endpoint: endpoint,
        track: UpdateTrack.public,
        publicKey: publicKey,
        cache: File('${root.path}/public-feed.json'),
      );
      addTearDown(feed.close);
      final url = endpoint.resolve(
        'Todorbit-1.0.19-beta.32-win-x64-portable.zip',
      );
      final beta = await sign(
        track: 'public',
        candidate: release(version: '1.0.19-beta.32', build: 55, url: url),
      );
      const device = UpdateDevice('1.0.19-beta.31', 54, [
        UpdateTarget.windowsPortable,
      ]);
      final approved = await feed.verify(beta);
      expect(device.select(approved.release)?.uri, url);

      final dev = await sign(candidate: release(url: url));
      await expectLater(feed.verify(dev), throwsFormatException);
      final mislabeledDev = await sign(
        track: 'public',
        candidate: release(url: url),
      );
      await expectLater(feed.verify(mislabeledDev), throwsFormatException);
    },
  );

  _networkTest(
    'higher-sequence withdrawal persists and blocks a replay',
    () async {
      final feed = openFeed();
      addTearDown(feed.close);
      final original = envelope;
      expect((await feed.refresh()).release, isNotNull);
      envelope = await sign(sequence: 2);
      expect((await feed.refresh()).release, isNull);
      final reopened = openFeed();
      addTearDown(reopened.close);
      expect((await reopened.cached())!.release, isNull);
      envelope = original;
      await expectLater(reopened.refresh(), throwsFormatException);
      envelope = await sign(sequence: 2, candidate: release());
      await expectLater(reopened.refresh(), throwsFormatException);
    },
  );

  _networkTest(
    'expired metadata and downgrade or incompatible targets are rejected',
    () async {
      final feed = openFeed();
      addTearDown(feed.close);
      await expectLater(
        feed.verify(
          await sign(
            validity: const Duration(seconds: 30),
            candidate: release(),
          ),
        ),
        throwsFormatException,
      );
      const installed = UpdateDevice('1.0.0-dev.1', 2, [
        UpdateTarget.windowsPortable,
      ]);
      expect(installed.select((await feed.refresh()).release), isNull);
      envelope = await sign(
        sequence: 2,
        candidate: release(build: 3, version: '0.9.0-dev.8'),
      );
      expect(installed.select((await feed.refresh()).release), isNull);
      envelope = await sign(
        sequence: 3,
        candidate: release(build: 3, target: 'androidX64'),
      );
      await expectLater(feed.refresh(), throwsFormatException);
      envelope = await sign(
        sequence: 3,
        candidate: release(
          target: 'androidX64',
          build: 3,
          url: origin.resolve('fixture.apk'),
        ),
      );
      expect(installed.select((await feed.refresh()).release), isNull);
    },
  );

  _networkTest(
    'both historical preferences preserve their background check setting',
    () async {
      final file = File('${root.path}/update-settings.json');
      final store = UpdatePreferenceStore(file);
      expect((await store.load()).automaticDownloads, isTrue);
      for (final channel in ['stable', 'prerelease']) {
        await file.writeAsString(
          jsonEncode({
            'version': 1,
            'channel': channel,
            'automaticChecks': channel == 'stable',
          }),
        );
        final migrated = await store.load();
        expect(migrated.automaticChecks, channel == 'stable');
        expect(migrated.automaticDownloads, isFalse);
        await store.save(migrated.copyWith(automaticDownloads: true));
        expect((await store.load()).automaticDownloads, isTrue);
      }
    },
  );

  UpdateController controller({
    Future<bool> Function()? allowed,
    Future<void> Function(int)? checkSpace,
    UpdateInstallation? install,
    UpdateVerification? verify,
  }) => UpdateController(
    feed: openFeed(),
    device: const UpdateDevice('1.0.0-dev.1', 1, [
      UpdateTarget.windowsPortable,
    ]),
    store: UpdatePreferenceStore(File('${root.path}/prefs.json')),
    storage: Directory('${root.path}/packages'),
    verify: verify ?? (_, _, _) async {},
    checkSpace: checkSpace ?? (_) async {},
    installPackage: install ?? (_, _, _, _) async {},
    automaticDownloadAllowed: allowed ?? () async => true,
  );

  _networkTest(
    'stages in the background, coalesces commands and installs on a safe exit',
    () async {
      final verification = Completer<void>();
      final verifying = Completer<void>();
      final restarts = <bool>[];
      final updates = controller(
        verify: (_, _, _) async {
          verifying.complete();
          await verification.future;
        },
        install: (_, _, file, restart) async {
          expect(await file.readAsBytes(), bytes);
          restarts.add(restart);
        },
      );
      addTearDown(updates.dispose);
      await updates.start();
      final automatic = updates.check(automatic: true);
      await verifying.future.timeout(const Duration(seconds: 10));
      expect(updates.phase, UpdatePhase.verifying);
      await updates.check();
      await updates.install();
      expect(downloads, 1);
      expect(restarts, isEmpty);
      verification.complete();
      await automatic;
      expect(updates.ready, isTrue);
      await updates.install(restart: false);
      expect(restarts, [false]);
      await updates.install();
      expect(restarts, [false, true]);
    },
  );

  _networkTest('a rejected range restarts the signed download once', () async {
    rejectRange = true;
    final digest = hashes.sha256.convert(bytes).toString();
    final target = File('${root.path}/packages/$digest/fixture.zip');
    await target.parent.create(recursive: true);
    await File('${target.path}.part').writeAsBytes(bytes.take(5).toList());
    await File('${target.path}.part.json').writeAsString(
      jsonEncode(
        ResumableUpdateDownload.identity(
          origin.resolve('fixture.zip'),
          bytes.length,
          digest,
          '1.0.0-dev.2+2',
        ),
      ),
    );
    final neededSpace = <int>[];
    final updates = controller(
      checkSpace: (needed) async => neededSpace.add(needed),
    );
    addTearDown(updates.dispose);
    await updates.start();
    await updates.download();
    expect(ranges, ['bytes=5-', null]);
    expect(neededSpace, [bytes.length - 5, bytes.length]);
    expect(updates.ready, isTrue);
    expect(await target.readAsBytes(), bytes);
  });

  _networkTest('withdrawn release cannot be installed after staging', () async {
    final updates = controller(
      install: (_, _, _, _) async => fail('withdrawn package'),
    );
    addTearDown(updates.dispose);
    await updates.start();
    await updates.check();
    expect(updates.ready, isTrue);
    envelope = await sign(sequence: 2);
    await updates.install();
    expect(updates.available, isFalse);
    expect(updates.phase, UpdatePhase.current);
  });

  _networkTest(
    'metering, storage failure, tampering and offline cache',
    () async {
      final updates = controller(
        allowed: () async => false,
        checkSpace: (_) async =>
            throw const FileSystemException('Insufficient space'),
      );
      addTearDown(updates.dispose);
      await updates.start();
      await updates.check(automatic: true);
      expect(downloads, 0);
      expect(updates.available, isTrue);
      await updates.download();
      expect(updates.phase, UpdatePhase.failed);
      expect(downloads, 0);

      final reopened = controller();
      addTearDown(reopened.dispose);
      await reopened.start();
      expect(reopened.available, isTrue);
      tamper = true;
      await reopened.download();
      expect(reopened.phase, UpdatePhase.failed);
      expect(reopened.ready, isFalse);
      offline = true;
      await reopened.check();
      expect(reopened.available, isTrue);
    },
  );

  testWidgets('signed availability dots and layout survive visiting the page', (
    tester,
  ) async {
    final updates = controller(allowed: () async => false);
    await tester.runAsync(() async {
      await updates.start();
      await updates.check();
    });
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UpdateScope(
        notifier: updates,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  UpdateDot(
                    child: IconButton(
                      icon: const Icon(Icons.settings),
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => const UpdatePanel(android: true),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(Badge), findsOneWidget);
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('Automatic updates'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(Badge), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    updates.dispose();
  });
}
