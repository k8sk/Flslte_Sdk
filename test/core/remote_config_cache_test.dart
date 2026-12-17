import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/remote_config_manager_harness.dart';

void main() {
  group('signature and hash', () {
    test('a tampered manifest is rejected', () async {
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      await publishRemoteConfigManager(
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
      final manager = await createRemoteConfigManager(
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
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 2,
        files: <String, List<int>>{'panels.json': utf8Bytes('{"a":1}')},
      );
      urls['https://a.test/panels.json'] = utf8Bytes('{"a":999}');
      final manager = await createRemoteConfigManager(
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
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 2,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
      );
      urls.remove('https://a.test/panels.json');
      final store = MemorySnapshotStore();
      final manager = await createRemoteConfigManager(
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
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 2,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
        expiresAt: '2026-11-01T00:00:00Z',
      );
      final manager = await createRemoteConfigManager(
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
        await publishRemoteConfigManager(
          signer: signer,
          urls: urls,
          root: 'https://a.test',
          generation: 2,
          files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
          expiresAt: '2026-11-28T00:00:00Z',
        );
        final manager = await createRemoteConfigManager(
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
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 2,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
        schemaVersion: 5,
      );
      final manager = await createRemoteConfigManager(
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
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 4,
        files: <String, List<int>>{'panels.json': utf8Bytes('{"k":"v"}')},
      );
      final first = await createRemoteConfigManager(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
        store: store,
      );
      await first.refresh();
      expect(first.readText('panels.json'), '{"k":"v"}');

      final restarted = await createRemoteConfigManager(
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
        final manager = await createRemoteConfigManager(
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
