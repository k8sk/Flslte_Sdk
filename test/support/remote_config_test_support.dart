import 'dart:convert';

import 'package:flslte_sdk/flslte_sdk.dart';

import 'config_fixture.dart';

export 'config_fixture.dart';

Map<String, dynamic> remotePanels({
  String root = 'https://api.example',
  bool failHealthProbe = false,
}) => <String, dynamic>{
  'cluster_id': 'prod',
  'panel_type': 'xboard',
  if (failHealthProbe)
    'health_check': <String, dynamic>{'failure_threshold': 1},
  'endpoints': <dynamic>[
    <String, dynamic>{'id': 'primary', 'base_url': root, 'priority': 1},
  ],
};

Future<Map<String, List<int>>> publishRemoteConfig({
  required SigningFixture signer,
  required String root,
  required int generation,
  String endpoint = 'https://api.example',
  int schemaVersion = 1,
  bool failHealthProbe = false,
}) async {
  final files = <String, List<int>>{
    'panels.json': utf8.encode(
      jsonEncode(
        remotePanels(root: endpoint, failHealthProbe: failHealthProbe),
      ),
    ),
  };
  final urls = <String, List<int>>{'$root/panels.json': files['panels.json']!};
  urls['$root/index.json'] = utf8.encode(
    await signer.signManifest(
      manifestBody(
        generation: generation,
        files: files,
        schemaVersion: schemaVersion,
      ),
    ),
  );
  return urls;
}

RemoteConfigSource createRemoteConfigSource({
  required SigningFixture signer,
  required Map<String, List<int>> urls,
  required List<String> mirrors,
  ConfigSnapshotStore? store,
  HealthProbe probe = PanelResolverFactory.alwaysHealthy,
  String fallback = 'https://fallback.example',
}) => RemoteConfigSource(
  bootstrap: BootstrapConfig(mirrors: mirrors, publicKeys: signer.trustKeys),
  fallbackEndpoints: const <ApiEndpoint>[],
  fallbackClusterId: 'prod',
  panelType: 'xboard',
  store: store ?? MemorySnapshotStore(),
  logger: SdkLogger(const LogConfig()),
  probe: probe,
  fetch: mapFetcher(urls),
  builtInBaseUrl: fallback,
  clock: () => DateTime.utc(2026, 12, 1),
);
