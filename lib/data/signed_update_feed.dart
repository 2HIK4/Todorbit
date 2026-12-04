import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as hashes;
import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as path;

import 'software_update_service.dart';

enum UpdateTrack { public, dev }

enum UpdateTarget {
  windowsSetup,
  windowsPortable,
  androidArm64,
  androidX64,
  androidUniversal,
}

class SignedUpdatePackage {
  const SignedUpdatePackage(this.target, this.uri, this.size, this.digest);

  final UpdateTarget target;
  final Uri uri;
  final int size;
  final String digest;
}

class SignedUpdateRelease {
  const SignedUpdateRelease(
    this.version,
    this.build,
    this.notes,
    this.packages,
  );

  final String version;
  final int build;
  final String notes;
  final Map<UpdateTarget, SignedUpdatePackage> packages;
}

class SignedUpdateManifest {
  const SignedUpdateManifest(
    this.sequence,
    this.expires,
    this.payloadDigest,
    this.release,
  );

  final int sequence;
  final DateTime expires;
  final String payloadDigest;
  final SignedUpdateRelease? release;
}

/// The signature covers exact payload bytes, including withdrawal, expiry,
/// release identity, supported targets and the expected package digests.
class SignedUpdateFeed {
  SignedUpdateFeed({
    required this.endpoint,
    required this.track,
    required this.publicKey,
    required this.cache,
    HttpClient? client,
    DateTime Function()? clock,
  }) : _client = client ?? HttpClient(),
       _clock = clock ?? DateTime.now {
    if (!allows(endpoint) || publicKey.length != 32) {
      throw const FormatException('Invalid update feed configuration.');
    }
    _client.connectionTimeout = const Duration(seconds: 10);
  }

  static const maxEnvelopeBytes = 128 * 1024;
  static const maxPackageBytes = 1024 * 1024 * 1024;
  static final _strictVersion = RegExp(
    r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$',
  );
  static final _digest = RegExp(r'^[0-9a-f]{64}$');
  static final _filename = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}$');

  final Uri endpoint;
  final UpdateTrack track;
  final List<int> publicKey;
  final File cache;
  final HttpClient _client;
  final DateTime Function() _clock;

  String get identity => track == UpdateTrack.dev
      ? 'io.github.hik4.todorbit.dev'
      : 'io.github.hik4.todorbit';

  bool allows(Uri uri) {
    if (uri.userInfo.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        uri.host.isEmpty) {
      return false;
    }
    if (track == UpdateTrack.dev) {
      return uri.scheme == endpoint.scheme &&
          uri.host == endpoint.host &&
          uri.port == endpoint.port &&
          (uri.scheme == 'https' ||
              (uri.scheme == 'http' && uri.host == '127.0.0.1'));
    }
    return uri.scheme == 'https' &&
        (uri.host == endpoint.host && uri.port == endpoint.port ||
            SoftwareUpdateService.approvedDownload(uri));
  }

  Future<SignedUpdateManifest?> cached() async {
    final manifest = await _readCache();
    return manifest != null && manifest.expires.isAfter(_clock())
        ? manifest
        : null;
  }

  Future<SignedUpdateManifest?> _readCache() async {
    if (!await cache.exists()) return null;
    if (await cache.length() > maxEnvelopeBytes) {
      throw const FormatException('Update cache exceeds the metadata limit.');
    }
    // Keep expired signed data as the replay high-water mark.
    return verify(await cache.readAsBytes(), requireFresh: false);
  }

  Future<SignedUpdateManifest> refresh({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final previous = await _readCache();
    final request = await _client.getUrl(endpoint).timeout(timeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final response = await request.close().timeout(timeout);
    if (response.statusCode != HttpStatus.ok ||
        response.contentLength > maxEnvelopeBytes) {
      request.abort();
      throw HttpException('Update feed unavailable (${response.statusCode}).');
    }
    final bytes = <int>[];
    await (() async {
      await for (final chunk in response) {
        if (bytes.length + chunk.length > maxEnvelopeBytes) {
          throw const FormatException(
            'Update metadata exceeds the size limit.',
          );
        }
        bytes.addAll(chunk);
      }
    })().timeout(
      const Duration(seconds: 15),
      onTimeout: () {
        request.abort();
        throw TimeoutException('Update feed timed out.');
      },
    );
    final manifest = await verify(bytes);
    if (previous != null) {
      if (manifest.sequence < previous.sequence ||
          (manifest.sequence == previous.sequence &&
              manifest.payloadDigest != previous.payloadDigest)) {
        throw const FormatException(
          'Update feed sequence moved backwards or was reused.',
        );
      }
      if (manifest.sequence == previous.sequence) return manifest;
    }
    await cache.parent.create(recursive: true);
    final temporary = File('${cache.path}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    await temporary.rename(cache.path);
    return manifest;
  }

  Future<SignedUpdateManifest> verify(
    List<int> envelopeBytes, {
    bool requireFresh = true,
  }) async {
    if (envelopeBytes.length > maxEnvelopeBytes) {
      throw const FormatException('Update metadata exceeds the size limit.');
    }
    final envelope = _json(envelopeBytes);
    final payload = base64Decode(_text(envelope, 'payload'));
    final signature = base64Decode(_text(envelope, 'signature'));
    if (signature.length != 64 ||
        !await Ed25519().verify(
          payload,
          signature: Signature(
            signature,
            publicKey: SimplePublicKey(publicKey, type: KeyPairType.ed25519),
          ),
        )) {
      throw const FormatException('Could not authenticate update metadata.');
    }
    final data = _json(payload);
    if (data['schema'] != 1 ||
        data['track'] != track.name ||
        data['identity'] != identity) {
      throw const FormatException(
        'Update metadata is for another application.',
      );
    }
    final sequence = _positive(data, 'sequence', 9007199254740991);
    final issued = _timestamp(data, 'issued');
    final expires = _timestamp(data, 'expires');
    final now = _clock().toUtc();
    if (!expires.isAfter(issued) ||
        expires.difference(issued) > const Duration(days: 14) ||
        (requireFresh &&
            (!expires.isAfter(now) ||
                issued.isAfter(now.add(const Duration(minutes: 5)))))) {
      throw const FormatException(
        'Update metadata is outside its validity period.',
      );
    }
    if (!data.containsKey('release')) {
      throw const FormatException('Update status is missing.');
    }
    final raw = data['release'];
    return SignedUpdateManifest(
      sequence,
      expires,
      hashes.sha256.convert(payload).toString(),
      raw == null ? null : _release(raw),
    );
  }

  SignedUpdateRelease _release(Object raw) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Invalid release.');
    }
    final version = _text(raw, 'version');
    if (version.length > 80 ||
        !_strictVersion.hasMatch(version) ||
        UpdateVersion.parse(version) == null) {
      throw const FormatException('Invalid update version.');
    }
    if (track == UpdateTrack.public &&
        RegExp(r'-dev(\.|$)', caseSensitive: false).hasMatch(version)) {
      throw const FormatException('A developer build is not a public update.');
    }
    final build = _positive(raw, 'build', 2100000000);
    final notes = _text(raw, 'notes');
    if (notes.length > 4000) {
      throw const FormatException('Release notes are too long.');
    }
    if (!RegExp(r'^[0-9a-f]{40}$').hasMatch(_text(raw, 'commit'))) {
      throw const FormatException('Release source revision is missing.');
    }
    final entries = raw['packages'];
    if (entries is! List ||
        entries.isEmpty ||
        entries.length > UpdateTarget.values.length) {
      throw const FormatException('Invalid update packages.');
    }
    final packages = <UpdateTarget, SignedUpdatePackage>{};
    for (final entry in entries) {
      if (entry is! Map<String, dynamic>) {
        throw const FormatException('Invalid package.');
      }
      final target = UpdateTarget.values.asNameMap()[_text(entry, 'target')];
      final uri = Uri.tryParse(_text(entry, 'url'));
      final digest = _text(entry, 'sha256');
      final size = _positive(entry, 'size', maxPackageBytes);
      if (target == null ||
          packages.containsKey(target) ||
          uri == null ||
          !allows(uri) ||
          uri.pathSegments.isEmpty ||
          !_filename.hasMatch(uri.pathSegments.last) ||
          !_digest.hasMatch(digest)) {
        throw const FormatException('Invalid or duplicate update package.');
      }
      final suffix = switch (target) {
        UpdateTarget.windowsSetup => '.exe',
        UpdateTarget.windowsPortable => '.zip',
        _ => '.apk',
      };
      if (path.extension(uri.path) != suffix) {
        throw const FormatException('Wrong update file type.');
      }
      packages[target] = SignedUpdatePackage(target, uri, size, digest);
    }
    return SignedUpdateRelease(
      version,
      build,
      notes,
      Map.unmodifiable(packages),
    );
  }

  void close() => _client.close(force: true);

  static Map<String, dynamic> _json(List<int> bytes) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is Map<String, dynamic>) return decoded;
    throw const FormatException('Invalid update metadata.');
  }

  static String _text(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is String) return value;
    throw FormatException('Invalid update metadata field $key.');
  }

  static int _positive(Map<String, dynamic> data, String key, int max) {
    final value = data[key];
    if (value is int && value > 0 && value <= max) return value;
    throw FormatException('Invalid update metadata field $key.');
  }

  static DateTime _timestamp(Map<String, dynamic> data, String key) {
    final text = _text(data, key);
    final value = DateTime.tryParse(text);
    if (value != null && value.toIso8601String() == text) return value;
    throw FormatException('Invalid update timestamp $key.');
  }
}
