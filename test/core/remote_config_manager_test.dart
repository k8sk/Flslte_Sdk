import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/config_fixture.dart';

const _now = '2026-12-01T00:00:00Z';

/// Builds a manager over [urls] that trusts [signer]'s key.
///
/// The signer must be the same one that published the manifests; a manager
/// built with a fresh key would reject every manifest for the wrong reason.
Future<RemoteConfigManager> _harness({
  required Map<String, List<int>> urls,
  required List<String> mirrorRoots,
  required SigningFixture signer,
  ConfigSnapshotStore? store,
  Duration? grace,
  int maxSchemaVersion = 1,
  DateTime? clock,
}) async {
  final fetcher = mapFetcher(urls);
  final validator = ConfigValidator(
    verifier: ConfigSignatureVerifier(signer.trustStore),
    fetch: fetcher,
    logger: SdkLogger(const LogConfig()),
    schemaPolicy: ConfigSchemaPolicy(
      maxVersion: maxSchemaVersion,
      graceForExpiry: grace,
    ),
  );
  return RemoteConfigManager(
    mirrors: <ConfigMirror>[
      for (var i = 0; i < mirrorRoots.length; i++)
        ConfigMirror(id: 'mirror-$i', rootUrl: mirrorRoots[i]),
    ],
    validator: validator,
    store: store ?? MemorySnapshotStore(),
    logger: SdkLogger(const LogConfig()),
    fetch: fetcher,
    clock: () => clock ?? DateTime.parse(_now),
  );
}

/// Registers [files] under [root] and returns the signed index bytes.
Future<void> _publish({
  required SigningFixture signer,
  required Map<String, List<int>> urls,
  required String root,
  required int generation,
  required Map<String, List<int>> files,
  String? expiresAt,
  int schemaVersion = 1,
  bool required = true,
}) async {
  for (final entry in files.entries) {
    urls['$root/${entry.key}'] = entry.value;
  }
  final index = await signer.signManifest(
    manifestBody(
      generation: generation,
      files: files,
      expiresAt: expiresAt,
      schemaVersion: schemaVersion,
      required: required,
    ),
  );
  urls['$root/index.json'] = utf8Bytes(index);
}

void main() {
  group('mirror selection', () {
    test('commits the highest valid generation across mirrors', () async {
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 5,
        files: <String, List<int>>{'panels.json': utf8Bytes('{"g":5}')},
      );
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://b.test',
        generation: 7,
        files: <String, List<int>>{'panels.json': utf8Bytes('{"g":7}')},
      );
      final manager = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test', 'https://b.test'],
      );

      final result = await manager.refresh();

      expect(result.outcome, RefreshOutcome.committed);
      expect(result.generation, 7);
    });

    test('one reachable mirror is enough', () async {
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://b.test',
        generation: 3,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
      );
      final manager = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://dead.test', 'https://b.test'],
      );

      final result = await manager.refresh();

      expect(result.outcome, RefreshOutcome.committed);
      expect(result.generation, 3);
    });

    test('reports unavailable when no mirror answers', () async {
      final signer = await SigningFixture.create();
      final manager = await _harness(
        urls: <String, List<int>>{},
        signer: signer,
        mirrorRoots: <String>['https://dead.test'],
      );
      final result = await manager.refresh();
      expect(result.outcome, RefreshOutcome.unavailable);
    });
  });

  group('rollback protection', () {
    test('refuses a generation below the accepted one', () async {
      final store = MemorySnapshotStore();
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 9,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
      );
      final first = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
        store: store,
      );
      expect((await first.refresh()).outcome, RefreshOutcome.committed);

      // An attacker replays an older, still-validly-signed generation.
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 4,
        files: <String, List<int>>{'panels.json': utf8Bytes('{"old":true}')},
      );
      final second = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
        store: store,
      );

      final result = await second.refresh();

      expect(result.outcome, RefreshOutcome.unavailable);
      expect(
        result.rejections.values,
        contains(SnapshotRejection.generationRollback),
      );
      expect(await store.readAcceptedGeneration(), 9);
    });

    test('the same generation is up to date, not recomitted', () async {
      final store = MemorySnapshotStore();
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 9,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
      );
      await (await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
        store: store,
      )).refresh();

      final again = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
        store: store,
      );

      expect((await again.refresh()).outcome, RefreshOutcome.upToDate);
    });
  });

  group('mirror disagreement', () {
    test(
      'two answers for one generation with different bytes are refused',
      () async {
        final urls = <String, List<int>>{};
        final signer = await SigningFixture.create();
        await _publish(
          signer: signer,
          urls: urls,
          root: 'https://a.test',
          generation: 6,
          files: <String, List<int>>{'panels.json': utf8Bytes('{"v":"a"}')},
        );
        await _publish(
          signer: signer,
          urls: urls,
          root: 'https://b.test',
          generation: 6,
          files: <String, List<int>>{'panels.json': utf8Bytes('{"v":"b"}')},
        );
        final store = MemorySnapshotStore();
        final manager = await _harness(
          urls: urls,
          signer: signer,
          mirrorRoots: <String>['https://a.test', 'https://b.test'],
          store: store,
        );

        final result = await manager.refresh();

        expect(result.outcome, RefreshOutcome.conflict);
        expect(await store.readAcceptedGeneration(), 0);
      },
    );

    test('identical content from both mirrors commits normally', () async {
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      final files = <String, List<int>>{
        'panels.json': utf8Bytes('{"v":"same"}'),
      };
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 6,
        files: files,
      );
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://b.test',
        generation: 6,
        files: files,
      );
      final manager = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test', 'https://b.test'],
      );

      expect((await manager.refresh()).outcome, RefreshOutcome.committed);
    });
  });

  group('signature and hash', () {
    test('a tampered manifest is rejected', () async {
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 2,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
      );
      final raw = String.fromCharCodes(urls['https://a.test/index.json']!);
      urls['https://a.test/index.json'] = utf8Bytes(
        raw.replaceFirst('"release_id":"test-2"', '"release_id":"evil"'),
      );
      final manager = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
      );

      final result = await manager.refresh();

      expect(result.outcome, RefreshOutcome.unavailable);
      expect(
        result.rejections.values,
        contains(SnapshotRejection.signatureInvalid),
      );
    });

    test('a file whose hash does not match is rejected', () async {
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 2,
        files: <String, List<int>>{'panels.json': utf8Bytes('{"a":1}')},
      );
      urls['https://a.test/panels.json'] = utf8Bytes('{"a":999}');
      final manager = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
      );

      final result = await manager.refresh();

      expect(result.outcome, RefreshOutcome.unavailable);
      expect(
        result.rejections.values,
        contains(SnapshotRejection.hashMismatch),
      );
    });

    test('a missing required file blocks the whole snapshot', () async {
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 2,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
      );
      urls.remove('https://a.test/panels.json');
      final store = MemorySnapshotStore();
      final manager = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
        store: store,
      );

      final result = await manager.refresh();

      expect(result.outcome, RefreshOutcome.unavailable);
      expect(await store.readAcceptedGeneration(), 0);
    });
  });

  group('expiry', () {
    test('an expired manifest is rejected', () async {
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 2,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
        expiresAt: '2026-11-01T00:00:00Z',
      );
      final manager = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
      );

      final result = await manager.refresh();

      expect(result.rejections.values, contains(SnapshotRejection.expired));
    });

    test(
      'the grace window extends usability without relaxing checks',
      () async {
        final urls = <String, List<int>>{};
        final signer = await SigningFixture.create();
        await _publish(
          signer: signer,
          urls: urls,
          root: 'https://a.test',
          generation: 2,
          files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
          expiresAt: '2026-11-28T00:00:00Z',
        );
        final manager = await _harness(
          urls: urls,
          signer: signer,
          mirrorRoots: <String>['https://a.test'],
          grace: const Duration(days: 7),
        );

        expect((await manager.refresh()).outcome, RefreshOutcome.committed);
      },
    );
  });

  group('schema', () {
    test('a newer schema than this build understands is refused', () async {
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 2,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
        schemaVersion: 5,
      );
      final manager = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
      );

      final result = await manager.refresh();

      expect(
        result.rejections.values,
        contains(SnapshotRejection.schemaUnsupported),
      );
    });
  });

  group('atomic commit and cache', () {
    test('the committed snapshot is readable and survives a restart', () async {
      final store = MemorySnapshotStore();
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      await _publish(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 4,
        files: <String, List<int>>{'panels.json': utf8Bytes('{"k":"v"}')},
      );
      final first = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
        store: store,
      );
      await first.refresh();
      expect(first.readText('panels.json'), '{"k":"v"}');

      final restarted = await _harness(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
        store: store,
      );
      await restarted.restoreCached();

      expect(restarted.readText('panels.json'), '{"k":"v"}');
    });

    test(
      'no config at all leaves active files empty rather than throwing',
      () async {
        final signer = await SigningFixture.create();
        final manager = await _harness(
          urls: <String, List<int>>{},
          signer: signer,
          mirrorRoots: <String>['https://dead.test'],
        );
        await manager.restoreCached();
        expect(manager.activeFiles, isNull);
        expect(manager.readText('panels.json'), isNull);
      },
    );
  });
}
