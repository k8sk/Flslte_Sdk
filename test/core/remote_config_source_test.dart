import 'dart:async';
import 'dart:convert';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/remote_config_test_support.dart';

void main() {
  test('rejects a signed panel file that is not UTF-8', () async {
    final signer = await SigningFixture.create();
    final files = <String, List<int>>{
      'panels.json': <int>[255],
    };
    final urls = <String, List<int>>{
      'https://a.test/panels.json': files['panels.json']!,
      'https://a.test/index.json': utf8.encode(
        await signer.signManifest(manifestBody(generation: 1, files: files)),
      ),
    };
    final source = createRemoteConfigSource(
      signer: signer,
      urls: urls,
      mirrors: const <String>['https://a.test'],
    );

    await source.load();

    expect(await source.refresh(), RemoteConfigRefreshState.rejected);
    expect(source.state, RemoteConfigSourceState.fallback);
    expect(source.generation, 0);
    await source.dispose();
  });

  test('uses the highest valid generation across mirror URLs', () async {
    final signer = await SigningFixture.create();
    final first = await publishRemoteConfig(
      signer: signer,
      root: 'https://a.test',
      generation: 2,
      endpoint: 'https://a-api.example',
    );
    final second = await publishRemoteConfig(
      signer: signer,
      root: 'https://b.test',
      generation: 4,
      endpoint: 'https://b-api.example',
    );
    final urls = <String, List<int>>{...first, ...second};
    final source = createRemoteConfigSource(
      signer: signer,
      urls: urls,
      mirrors: const <String>['https://a.test', 'https://b.test'],
    );

    await source.load();
    expect(await source.refresh(), RemoteConfigRefreshState.updated);

    expect(source.state, RemoteConfigSourceState.remote);
    expect(source.resolver!.current!.baseUrl, 'https://b-api.example');
    expect(source.mirrorRoots, const <String>[
      'https://a.test',
      'https://b.test',
    ]);
    await source.dispose();
  });

  test('accepts a manifest document URL as a mirror address', () {
    expect(
      RemoteConfigSourceFactory.normalizeMirrorRoot(
        'https://a.test/config/index.json',
      ),
      'https://a.test/config',
    );
  });

  test('uses the built-in endpoint when every mirror is unavailable', () async {
    final signer = await SigningFixture.create();
    final source = createRemoteConfigSource(
      signer: signer,
      urls: const <String, List<int>>{},
      mirrors: const <String>['https://dead.test'],
      fallback: 'https://builtin.example',
    );

    await source.load();
    expect(await source.refresh(), RemoteConfigRefreshState.unavailable);

    expect(source.state, RemoteConfigSourceState.fallback);
    expect(source.resolver!.current!.baseUrl, 'https://builtin.example');
    await source.dispose();
  });

  test(
    'rejects fallback endpoints that resolve to no usable address',
    () async {
      final signer = await SigningFixture.create();
      final source = RemoteConfigSource(
        bootstrap: BootstrapConfig(
          mirrors: const <String>[],
          publicKeys: signer.trustKeys,
        ),
        fallbackEndpoints: <ApiEndpoint>[
          ApiEndpoint(
            id: 'invalid',
            clusterId: 'prod',
            baseUrl: '',
            priority: 1,
            panelType: 'xboard',
          ),
        ],
        fallbackClusterId: 'prod',
        panelType: 'xboard',
        store: MemorySnapshotStore(),
        logger: SdkLogger(const LogConfig()),
        fetch: (_) async => const <int>[],
        probe: PanelResolverFactory.alwaysHealthy,
      );

      await expectLater(source.load(), throwsA(isA<ConfigException>()));
      await source.dispose();
    },
  );

  test('returns fallback while a config mirror is still pending', () async {
    final signer = await SigningFixture.create();
    final pendingFetch = Completer<List<int>>();
    final source = RemoteConfigSource(
      bootstrap: BootstrapConfig(
        mirrors: const <String>['https://slow.test'],
        publicKeys: signer.trustKeys,
        fetchTimeout: const Duration(milliseconds: 5),
      ),
      fallbackEndpoints: const <ApiEndpoint>[],
      fallbackClusterId: 'prod',
      panelType: 'xboard',
      store: MemorySnapshotStore(),
      logger: SdkLogger(const LogConfig()),
      fetch: (_) => pendingFetch.future,
      probe: PanelResolverFactory.alwaysHealthy,
      builtInBaseUrl: 'https://fallback.example',
    );

    final result = await source.load();

    expect(result.state, RemoteConfigSourceState.fallback);
    expect(source.resolver!.current!.baseUrl, 'https://fallback.example');
    await source.dispose();
  });

  test(
    'keeps fallback when all configured remote APIs fail health checks',
    () async {
      final signer = await SigningFixture.create();
      final urls = await publishRemoteConfig(
        signer: signer,
        root: 'https://a.test',
        generation: 1,
        endpoint: 'https://down-api.example',
        failHealthProbe: true,
      );
      final source = createRemoteConfigSource(
        signer: signer,
        urls: urls,
        mirrors: const <String>['https://a.test'],
        probe: (_) async => const ProbeResult.fault(),
      );

      await source.load();
      final outcome = await source.refresh();

      expect(source.state, RemoteConfigSourceState.fallback);
      expect(source.generation, 0);
      expect(outcome, RemoteConfigRefreshState.rejected);
      expect(source.resolver!.current!.baseUrl, 'https://fallback.example');
      await source.dispose();
    },
  );

  test(
    'keeps the last good snapshot when a remote update is unhealthy',
    () async {
      final signer = await SigningFixture.create();
      final store = MemorySnapshotStore();
      final urls = await publishRemoteConfig(
        signer: signer,
        root: 'https://a.test',
        generation: 1,
        endpoint: 'https://healthy-api.example',
      );
      final source = createRemoteConfigSource(
        signer: signer,
        urls: urls,
        mirrors: const <String>['https://a.test'],
        store: store,
        probe: (endpoint) async => endpoint.baseUrl.contains('down-api')
            ? const ProbeResult.fault()
            : const ProbeResult.healthy(1),
      );
      await source.load();
      await source.refresh();

      urls.addAll(
        await publishRemoteConfig(
          signer: signer,
          root: 'https://a.test',
          generation: 2,
          endpoint: 'https://down-api.example',
          failHealthProbe: true,
        ),
      );
      final outcome = await source.refresh();

      expect(outcome, RemoteConfigRefreshState.rejected);
      expect(source.state, RemoteConfigSourceState.degraded);
      expect(source.resolver!.current!.baseUrl, 'https://healthy-api.example');
      expect(source.generation, 1);
      expect(await store.readAcceptedGeneration(), 1);
      await source.dispose();
    },
  );
}
