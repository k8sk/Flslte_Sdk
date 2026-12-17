import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/remote_config_manager_harness.dart';

void main() {
  group('mirror selection', () {
    test('commits the highest valid generation across mirrors', () async {
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 5,
        files: <String, List<int>>{'panels.json': utf8Bytes('{"g":5}')},
      );
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://b.test',
        generation: 7,
        files: <String, List<int>>{'panels.json': utf8Bytes('{"g":7}')},
      );
      final manager = await createRemoteConfigManager(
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
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://b.test',
        generation: 3,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
      );
      final manager = await createRemoteConfigManager(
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
      final manager = await createRemoteConfigManager(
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
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 9,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
      );
      final first = await createRemoteConfigManager(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
        store: store,
      );
      expect((await first.refresh()).outcome, RefreshOutcome.committed);

      // An attacker replays an older, still-validly-signed generation.
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 4,
        files: <String, List<int>>{'panels.json': utf8Bytes('{"old":true}')},
      );
      final second = await createRemoteConfigManager(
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
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 9,
        files: <String, List<int>>{'panels.json': utf8Bytes('{}')},
      );
      await (await createRemoteConfigManager(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test'],
        store: store,
      )).refresh();

      final again = await createRemoteConfigManager(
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
        await publishRemoteConfigManager(
          signer: signer,
          urls: urls,
          root: 'https://a.test',
          generation: 6,
          files: <String, List<int>>{'panels.json': utf8Bytes('{"v":"a"}')},
        );
        await publishRemoteConfigManager(
          signer: signer,
          urls: urls,
          root: 'https://b.test',
          generation: 6,
          files: <String, List<int>>{'panels.json': utf8Bytes('{"v":"b"}')},
        );
        final store = MemorySnapshotStore();
        final manager = await createRemoteConfigManager(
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
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 6,
        files: files,
      );
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://b.test',
        generation: 6,
        files: files,
      );
      final manager = await createRemoteConfigManager(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test', 'https://b.test'],
      );

      expect((await manager.refresh()).outcome, RefreshOutcome.committed);
    });

    test('same files with different signed metadata are refused', () async {
      final urls = <String, List<int>>{};
      final signer = await SigningFixture.create();
      final files = <String, List<int>>{
        'panels.json': utf8Bytes('{"v":"same"}'),
      };
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://a.test',
        generation: 7,
        files: files,
        releaseId: 'release-a',
      );
      await publishRemoteConfigManager(
        signer: signer,
        urls: urls,
        root: 'https://b.test',
        generation: 7,
        files: files,
        releaseId: 'release-b',
      );
      final store = MemorySnapshotStore();
      final manager = await createRemoteConfigManager(
        urls: urls,
        signer: signer,
        mirrorRoots: <String>['https://a.test', 'https://b.test'],
        store: store,
      );

      expect((await manager.refresh()).outcome, RefreshOutcome.conflict);
      expect(await store.readAcceptedGeneration(), 0);
    });
  });
}
