/// Compile-time entry point for remote configuration.
///
/// A device cannot learn where to download its config from the config itself,
/// so the mirror roots and the signing keys are baked into the build. The
/// private signing key never ships; only these public halves do.
class BootstrapConfig {
  const BootstrapConfig({
    required this.mirrors,
    required this.publicKeys,
    this.maxSchemaVersion = 1,
    this.graceForExpiry = const Duration(days: 7),
  });

  /// Mirror root URLs, tried concurrently.
  final List<String> mirrors;

  /// `key_id` to base64 raw 32-byte Ed25519 public key.
  ///
  /// Several entries support rotation: the new key ships before the old one is
  /// retired, and a manifest naming either verifies.
  final Map<String, String> publicKeys;

  /// Highest config `schema_version` this build understands.
  final int maxSchemaVersion;

  /// How long an expired config stays usable after `expires_at`.
  final Duration? graceForExpiry;
}
