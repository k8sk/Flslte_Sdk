import 'dart:convert';

import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/remote_config_test_support.dart';

void main() {
  test('restores a cached snapshot before touching the network', () async {
    final signer = await SigningFixture.create();
    final store = MemorySnapshotStore();
    final firstUrls = await publishRemoteConfig(
      signer: signer,
      root: 'https://a.test',
      generation: 1,
      endpoint: 'https://cached-api.example',
    );
    final first = createRemoteConfigSource(
      signer: signer,
      urls: firstUrls,
      mirrors: const <String>['https://a.test'],
      store: store,
    );
    await first.load();
    await first.refresh();
    await first.dispose();

    final restarted = createRemoteConfigSource(
      signer: signer,
      urls: const <String, List<int>>{},
      mirrors: const <String>['https://dead.test'],
      store: store,
    );
    final result = await restarted.load();

    expect(result.state, RemoteConfigSourceState.remote);
    expect(result.isRemote, isTrue);
    expect(restarted.resolver!.current!.baseUrl, 'https://cached-api.example');
    await restarted.dispose();
  });

  test('rejects a locally modified cached endpoint document', () async {
    final signer = await SigningFixture.create();
    final store = MemorySnapshotStore();
    final urls = await publishRemoteConfig(
      signer: signer,
      root: 'https://a.test',
      generation: 1,
      endpoint: 'https://signed-api.example',
    );
    final first = createRemoteConfigSource(
      signer: signer,
      urls: urls,
      mirrors: const <String>['https://a.test'],
      store: store,
    );
    await first.load();
    await first.refresh();
    await first.dispose();

    final encoded = jsonDecode((await store.readEncodedSnapshot())!) as Map;
    final manifest = encoded['manifest'] as Map;
    final tampered =
        jsonDecode(
              utf8.decode(
                base64Decode(
                  (encoded['files'] as Map)['panels.json'] as String,
                ),
              ),
            )
            as Map;
    final endpoint =
        (tampered['endpoints'] as List<dynamic>).single as Map<String, dynamic>;
    endpoint['base_url'] = 'https://attacker.example';
    (encoded['files'] as Map)['panels.json'] = base64Encode(
      utf8.encode(jsonEncode(tampered)),
    );
    encoded['manifest'] = manifest;
    await store.commit(jsonEncode(encoded), 1);

    final restarted = createRemoteConfigSource(
      signer: signer,
      urls: const <String, List<int>>{},
      mirrors: const <String>['https://dead.test'],
      store: store,
    );
    final result = await restarted.load();

    expect(result.state, RemoteConfigSourceState.fallback);
    expect(restarted.resolver!.current!.baseUrl, 'https://fallback.example');
    await restarted.dispose();

    final repaired = createRemoteConfigSource(
      signer: signer,
      urls: urls,
      mirrors: const <String>['https://a.test'],
      store: store,
    );
    await repaired.load();
    await repaired.refresh();
    expect(repaired.state, RemoteConfigSourceState.remote);
    expect(repaired.resolver!.current!.baseUrl, 'https://signed-api.example');
    await repaired.dispose();
  });

  test(
    'refresh swaps to the new endpoint and keeps the old on failure',
    () async {
      final signer = await SigningFixture.create();
      final store = MemorySnapshotStore();
      final urls = await publishRemoteConfig(
        signer: signer,
        root: 'https://a.test',
        generation: 1,
        endpoint: 'https://old-api.example',
      );
      final source = createRemoteConfigSource(
        signer: signer,
        urls: urls,
        mirrors: const <String>['https://a.test'],
        store: store,
      );
      await source.load();
      await source.refresh();
      final oldResolver = source.resolver;

      final newer = await publishRemoteConfig(
        signer: signer,
        root: 'https://a.test',
        generation: 2,
        endpoint: 'https://new-api.example',
      );
      urls.addAll(newer);
      final outcome = await source.refresh();

      expect(outcome, RemoteConfigRefreshState.updated);
      expect(source.resolver!.current!.baseUrl, 'https://new-api.example');
      expect(source.generation, 2);

      final cached = jsonDecode((await store.readEncodedSnapshot())!) as Map;
      final cachedFiles = cached['files'] as Map;
      final cachedPanels =
          jsonDecode(
                utf8.decode(base64Decode(cachedFiles['panels.json'] as String)),
              )
              as Map<String, dynamic>;
      final cachedEndpoint =
          (cachedPanels['endpoints'] as List<dynamic>).single
              as Map<String, dynamic>;
      cachedEndpoint['base_url'] = 'https://attacker.example';
      cachedFiles['panels.json'] = base64Encode(
        utf8.encode(jsonEncode(cachedPanels)),
      );
      await store.commit(jsonEncode(cached), 2);

      expect(await source.refresh(), RemoteConfigRefreshState.updated);
      expect(source.resolver!.current!.baseUrl, 'https://new-api.example');

      urls['https://a.test/index.json'] = utf8.encode('{broken');
      final failedOutcome = await source.refresh();

      expect(failedOutcome, RemoteConfigRefreshState.unavailable);
      expect(source.resolver!.current!.baseUrl, 'https://new-api.example');
      await source.dispose();
      expect(oldResolver, isNotNull);
    },
  );

  test('a malformed or mismatched panel type falls back to built-in', () async {
    final signer = await SigningFixture.create();
    final urls = await publishRemoteConfig(
      signer: signer,
      root: 'https://a.test',
      generation: 1,
      endpoint: 'https://remote-api.example',
    );
    final source = RemoteConfigSource(
      bootstrap: BootstrapConfig(
        mirrors: const <String>['https://a.test'],
        publicKeys: signer.trustKeys,
      ),
      fallbackEndpoints: const <ApiEndpoint>[],
      fallbackClusterId: 'prod',
      panelType: 'v2board',
      store: MemorySnapshotStore(),
      logger: SdkLogger(const LogConfig()),
      probe: PanelResolverFactory.alwaysHealthy,
      fetch: mapFetcher(urls),
      builtInBaseUrl: 'https://builtin.example',
      clock: () => DateTime.utc(2026, 12, 1),
    );

    final result = await source.load();

    expect(result.state, RemoteConfigSourceState.fallback);
    expect(source.resolver!.current!.baseUrl, 'https://builtin.example');
    await source.dispose();
  });
}
