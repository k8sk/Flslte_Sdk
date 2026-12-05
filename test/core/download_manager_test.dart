import 'dart:convert';

import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/config_fixture.dart';

/// Accepts packages whose bytes are exactly [acceptBytes].
class _AcceptingVerifier implements PackageVerifier {
  _AcceptingVerifier(this.acceptBytes);

  final List<int> acceptBytes;
  int calls = 0;

  @override
  Future<bool> verify({
    required String platform,
    required List<int> packageBytes,
  }) async {
    calls++;
    return packageBytes.length == acceptBytes.length;
  }
}

UpdateArtifact _artifact({
  String platform = 'android',
  String body = 'installer-bytes',
  String? shaOverride,
  int? sizeOverride,
}) => UpdateArtifact(
  platform: platform,
  url: 'https://dl.test/$platform',
  sha256: shaOverride ?? sha256Hex(utf8Bytes(body)),
  sizeBytes: sizeOverride,
);

void main() {
  group('integrity', () {
    test('returns bytes when hash and signature both pass', () async {
      final body = utf8Bytes('installer-bytes');
      final manager = DownloadManager(
        fetch: mapFetcher(<String, List<int>>{'https://dl.test/android': body}),
        verifier: _AcceptingVerifier(body),
      );

      final package = await manager.download(_artifact());

      expect(package.bytes, body);
      expect(package.sizeBytes, body.length);
    });

    test('a hash mismatch is refused before the verifier runs', () async {
      final verifier = _AcceptingVerifier(utf8Bytes('installer-bytes'));
      final manager = DownloadManager(
        fetch: mapFetcher(<String, List<int>>{
          'https://dl.test/android': utf8Bytes('installer-bytes'),
        }),
        verifier: verifier,
      );

      await expectLater(
        manager.download(
          _artifact(shaOverride: sha256Hex(utf8Bytes('something-else'))),
        ),
        throwsA(isA<UpdateException>()),
      );
      expect(verifier.calls, 0, reason: 'integrity fails before signature');
    });

    test(
      'an artifact with no sha256 is refused, not downloaded blindly',
      () async {
        final manager = DownloadManager(
          fetch: mapFetcher(<String, List<int>>{}),
          verifier: _AcceptingVerifier(utf8Bytes('x')),
        );

        await expectLater(
          manager.download(
            const UpdateArtifact(
              platform: 'android',
              url: 'https://dl.test/android',
              sha256: null,
            ),
          ),
          throwsA(isA<UpdateException>()),
        );
      },
    );

    test('a declared size that does not match is refused', () async {
      final body = utf8Bytes('installer-bytes');
      final manager = DownloadManager(
        fetch: mapFetcher(<String, List<int>>{'https://dl.test/android': body}),
        verifier: _AcceptingVerifier(body),
      );

      await expectLater(
        manager.download(_artifact(sizeOverride: body.length + 10)),
        throwsA(isA<UpdateException>()),
      );
    });
  });

  group('platform signature', () {
    test('a hash match alone is not enough to install', () async {
      // The whole point of §4.6: the manifest's sha256 comes from the same
      // publisher, so it cannot stand in for the installer's own signature.
      final body = utf8Bytes('installer-bytes');
      final manager = DownloadManager(
        fetch: mapFetcher(<String, List<int>>{'https://dl.test/android': body}),
        verifier: _AcceptingVerifier(utf8Bytes('different')),
      );

      await expectLater(
        manager.download(_artifact()),
        throwsA(isA<UpdateException>()),
      );
    });

    test('the default verifier denies everything', () async {
      final body = utf8Bytes('installer-bytes');
      final manager = DownloadManager(
        fetch: mapFetcher(<String, List<int>>{'https://dl.test/android': body}),
      );

      expect(manager.verifier, isA<DenyAllPackageVerifier>());
      await expectLater(
        manager.download(_artifact()),
        throwsA(isA<UpdateException>()),
      );
    });
  });

  group('update manager', () {
    UpdateManager manager({PackageVerifier? verifier}) => UpdateManager(
      fetch: mapFetcher(<String, List<int>>{
        'https://dl.test/android': utf8Bytes('installer-bytes'),
      }),
      logger: SdkLogger(const LogConfig()),
      verifier: verifier ?? _AcceptingVerifier(utf8Bytes('installer-bytes')),
    );

    test('parses a document and downloads for a platform', () async {
      final info = manager().parseUpdateDocument(
        utf8Bytes(
          jsonEncode(<String, dynamic>{
            'version': '1.5.0',
            'version_code': 15,
            'platforms': <String, dynamic>{
              'android': <String, dynamic>{
                'url': 'https://dl.test/android',
                'sha256': sha256Hex(utf8Bytes('installer-bytes')),
              },
            },
          }),
        ),
      )!;

      final package = await manager().download(info: info, platform: 'android');
      expect(package.sizeBytes, utf8Bytes('installer-bytes').length);
    });

    test('a release with no artifact for the platform is refused', () async {
      final info = manager().parseUpdateDocument(
        utf8Bytes(
          jsonEncode(<String, dynamic>{
            'version': '1.5.0',
            'platforms': <String, dynamic>{},
          }),
        ),
      )!;

      await expectLater(
        manager().download(info: info, platform: 'windows'),
        throwsA(isA<UpdateException>()),
      );
    });

    test('malformed json yields null rather than throwing', () {
      expect(manager().parseUpdateDocument(utf8Bytes('{not json')), isNull);
    });
  });
}
