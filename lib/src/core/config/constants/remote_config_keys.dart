/// File names and JSON fields used by remote configuration.
abstract final class RemoteConfigKeys {
  /// Signed manifest file.
  static const String manifestFile = 'index.json';

  /// Panel endpoint configuration file.
  static const String panelsFile = 'panels.json';

  /// Application update metadata file.
  static const String updateFile = 'app_update.json';

  /// Generation shared by manifests and stored snapshots.
  static const String generation = 'generation';

  /// Manifest file table and snapshot file table.
  static const String files = 'files';

  /// Snapshot's embedded manifest.
  static const String manifest = 'manifest';

  /// Manifest schema version.
  static const String schemaVersion = 'schema_version';

  /// Release identifier.
  static const String releaseId = 'release_id';

  /// Manifest publication timestamp.
  static const String publishedAt = 'published_at';

  /// Manifest expiry timestamp.
  static const String expiresAt = 'expires_at';

  /// Manifest file version.
  static const String fileVersion = 'version';

  /// SHA-256 file digest.
  static const String sha256 = 'sha256';

  /// Whether a manifest file is required.
  static const String required = 'required';

  /// Manifest signature block.
  static const String signature = 'signature';

  /// Signature algorithm.
  static const String algorithm = 'algorithm';

  /// Signature key identifier.
  static const String keyId = 'key_id';

  /// Signature bytes.
  static const String signatureValue = 'value';

  /// Endpoint identifier.
  static const String endpointId = 'id';

  /// Endpoint address.
  static const String endpointBaseUrl = 'base_url';

  /// Endpoint selection priority.
  static const String endpointPriority = 'priority';

  /// Endpoint or health-check enable flag.
  static const String enabled = 'enabled';

  /// Endpoint cluster identifier.
  static const String clusterId = 'cluster_id';

  /// Panel implementation name.
  static const String panelType = 'panel_type';

  /// Health-check policy.
  static const String healthCheck = 'health_check';

  /// Health-check interval in seconds.
  static const String intervalSeconds = 'interval_seconds';

  /// Health-check timeout in milliseconds.
  static const String timeoutMs = 'timeout_ms';

  /// Consecutive failures before an endpoint opens.
  static const String failureThreshold = 'failure_threshold';

  /// Consecutive successes before endpoint recovery.
  static const String recoveryThreshold = 'recovery_threshold';

  /// Endpoint list.
  static const String endpoints = 'endpoints';
}
