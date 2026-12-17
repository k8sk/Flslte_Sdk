import '../config/constants/http_constants.dart';

/// Bootstrap URLs and public keys used to verify remote configuration.
class BootstrapConfig {
  const BootstrapConfig({
    required this.mirrors,
    required this.publicKeys,
    this.maxSchemaVersion = 1,
    this.graceForExpiry = const Duration(days: 7),
    this.fetchTimeout = HttpConstants.configFetchTimeout,
  });

  /// Mirror roots or manifest URLs, fetched concurrently.
  final List<String> mirrors;

  /// `key_id` to base64 raw 32-byte Ed25519 public key.
  ///
  /// Include old and new keys during signing-key rotation.
  final Map<String, String> publicKeys;

  /// Highest config `schema_version` this build understands.
  final int maxSchemaVersion;

  /// How long an expired config stays usable after `expires_at`.
  final Duration? graceForExpiry;

  /// Maximum time allowed for one manifest or configuration file request.
  final Duration fetchTimeout;
}
