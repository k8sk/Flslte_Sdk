import 'package:flslte_sdk/flslte_sdk.dart';
import 'config_fixture.dart';

export 'config_fixture.dart';

const managerTestNow = '2026-12-01T00:00:00Z';

/// Builds a manager that trusts the fixture signer.
Future<RemoteConfigManager> createRemoteConfigManager({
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
    clock: () => clock ?? DateTime.parse(managerTestNow),
  );
}

/// Publishes signed fixture files under [root].
Future<void> publishRemoteConfigManager({
  required SigningFixture signer,
  required Map<String, List<int>> urls,
  required String root,
  required int generation,
  required Map<String, List<int>> files,
  String? releaseId,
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
      releaseId: releaseId,
      expiresAt: expiresAt,
      schemaVersion: schemaVersion,
      required: required,
    ),
  );
  urls['$root/index.json'] = utf8Bytes(index);
}
