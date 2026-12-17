import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/config_fixture.dart';
import '../support/mock_adapter.dart';

class _FailingSnapshotStore implements ConfigSnapshotStore {
  @override
  Future<int> readAcceptedGeneration() async => 0;

  @override
  Future<Map<String, List<int>>?> readCommitted() async => null;

  @override
  Future<String?> readEncodedSnapshot() async =>
      throw StateError('storage failed');

  @override
  Future<void> commit(String encodedSnapshot, int generation) async {}

  @override
  Future<void> clear() async {}
}

Future<Map<String, List<int>>> _publish(
  SigningFixture signer,
  int generation,
  String endpoint,
) async {
  final panelBytes = utf8.encode(
    jsonEncode(<String, dynamic>{
      'cluster_id': 'production',
      'panel_type': 'xboard',
      'health_check': <String, dynamic>{'enabled': false},
      'endpoints': <dynamic>[
        <String, dynamic>{
          'id': 'api-$generation',
          'base_url': endpoint,
          'priority': 1,
        },
      ],
    }),
  );
  final files = <String, List<int>>{'panels.json': panelBytes};
  return <String, List<int>>{
    'https://config.example/index.json': utf8.encode(
      await signer.signManifest(
        manifestBody(generation: generation, files: files),
      ),
    ),
    'https://config.example/panels.json': panelBytes,
  };
}

void main() {
  test('disposes the remote source when SDK initialization fails', () async {
    final signer = await SigningFixture.create();
    final source = RemoteConfigSource(
      bootstrap: BootstrapConfig(
        mirrors: const <String>['https://config.example'],
        publicKeys: signer.trustKeys,
      ),
      fallbackEndpoints: const <ApiEndpoint>[],
      fallbackClusterId: 'production',
      panelType: 'xboard',
      store: _FailingSnapshotStore(),
      logger: SdkLogger(const LogConfig()),
      fetch: mapFetcher(const <String, List<int>>{}),
      probe: PanelResolverFactory.alwaysHealthy,
      builtInBaseUrl: 'https://fallback.example',
    );

    await expectLater(
      FlslteSDK.initialize(
        baseUrl: 'https://fallback.example',
        panelType: 'xboard',
        remoteConfigSource: source,
      ),
      throwsA(isA<StateError>()),
    );

    expect(source.resolver, isNull);
  });

  test(
    'activates remote endpoints and updates auth origins after refresh',
    () async {
      final signer = await SigningFixture.create();
      final urls = await _publish(signer, 1, 'https://remote-one.example');
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{'email': 'user@example.com'},
        }),
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{'email': 'user@example.com'},
        }),
      ]);
      final source = RemoteConfigSource(
        bootstrap: BootstrapConfig(
          mirrors: const <String>['https://config.example/index.json'],
          publicKeys: signer.trustKeys,
        ),
        fallbackEndpoints: const <ApiEndpoint>[],
        fallbackClusterId: 'production',
        panelType: 'xboard',
        store: MemorySnapshotStore(),
        logger: SdkLogger(const LogConfig()),
        fetch: mapFetcher(urls),
        probe: PanelResolverFactory.alwaysHealthy,
        builtInBaseUrl: 'https://fallback.example',
      );
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://fallback.example',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: Dio()..httpClientAdapter = adapter),
        storageMode: TokenStorageMode.memory,
        remoteConfigSource: source,
      );
      await sdk.adoptAccessToken('session-token');

      await sdk.refreshRemoteConfig();
      await sdk.user.getInfo();
      expect(adapter.requests.single.uri.host, 'remote-one.example');
      expect(
        adapter.requests.single.headers[HttpConstants.headerAuthorization],
        'Bearer session-token',
      );

      urls.addAll(await _publish(signer, 2, 'https://remote-two.example'));
      expect(await sdk.refreshRemoteConfig(), RemoteConfigRefreshState.updated);
      await sdk.user.getInfo();

      expect(adapter.requests.last.uri.host, 'remote-two.example');
      expect(
        adapter.requests.last.headers[HttpConstants.headerAuthorization],
        'Bearer session-token',
      );
      await sdk.dispose();
    },
  );
}
