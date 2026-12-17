import '../logging/sdk_logger.dart';
import 'config_fetcher.dart';
import 'config_manifest.dart';
import 'config_signature.dart';
import 'config_snapshot.dart';

/// Why a candidate snapshot was rejected.
enum SnapshotRejection {
  signatureInvalid,
  expired,
  schemaUnsupported,
  generationRollback,
  generationConflict,
  hashMismatch,
  missingRequiredFile,
}

/// Outcome of validating one candidate.
class SnapshotVerdict {
  const SnapshotVerdict.ok(VerifiedSnapshot this.snapshot)
    : rejection = null,
      detail = null;

  const SnapshotVerdict.rejected(this.rejection, [this.detail])
    : snapshot = null;

  final VerifiedSnapshot? snapshot;
  final SnapshotRejection? rejection;
  final String? detail;

  bool get isOk => snapshot != null;
}

/// Versions this build understands, plus the expiry grace window.
class ConfigSchemaPolicy {
  const ConfigSchemaPolicy({this.maxVersion = 1, this.graceForExpiry});

  final int maxVersion;

  /// How long past `expires_at` a config stays usable. Signature, schema and
  /// generation checks still run during the grace window; only expiry relaxes.
  final Duration? graceForExpiry;

  bool accepts(int version) => version >= 0 && version <= maxVersion;
}

/// Validates a downloaded manifest and resolves it into a committed snapshot.
///
/// Order matters: signature first (nothing downstream is trusted otherwise),
/// then expiry, then schema, then the rollback guard, then per-file hashes.
/// Every failure is a rejection — never a partial accept.
class ConfigValidator {
  ConfigValidator({
    required ConfigSignatureVerifier verifier,
    required ConfigFetcher fetch,
    required SdkLogger logger,
    this.schemaPolicy = const ConfigSchemaPolicy(),
  }) : _verifier = verifier,
       _fetch = fetch,
       _logger = logger;

  final ConfigSignatureVerifier _verifier;
  final ConfigFetcher _fetch;
  final SdkLogger _logger;
  final ConfigSchemaPolicy schemaPolicy;

  /// Revalidates a locally stored snapshot before it can authorize endpoints.
  Future<VerifiedSnapshot?> validateCached({
    required VerifiedSnapshot snapshot,
    required int acceptedGeneration,
    required DateTime now,
  }) async {
    if (snapshot.generation != acceptedGeneration ||
        !await _verifier.verify(snapshot.manifest) ||
        !schemaPolicy.accepts(snapshot.manifest.schemaVersion) ||
        _expiryIssue(snapshot.manifest, now) != null) {
      return null;
    }
    for (final entry in snapshot.manifest.files.entries) {
      final bytes = snapshot.files[entry.key];
      if (bytes == null && !entry.value.required) {
        continue;
      }
      if (bytes == null || sha256Hex(bytes) != entry.value.sha256) {
        return null;
      }
    }
    return snapshot;
  }

  /// Validates [manifest] taken from [mirrorId].
  ///
  /// [acceptedGeneration] is the highest generation already committed, or 0.
  /// [fileUrlFor] resolves a manifest file name to a download URL.
  Future<SnapshotVerdict> validate({
    required ConfigManifest manifest,
    required String mirrorId,
    required int acceptedGeneration,
    required String Function(String name) fileUrlFor,
    required DateTime now,
  }) async {
    if (!await _verifier.verify(manifest)) {
      return const SnapshotVerdict.rejected(SnapshotRejection.signatureInvalid);
    }
    final expiry = _expiryIssue(manifest, now);
    if (expiry != null) {
      return expiry;
    }
    if (!schemaPolicy.accepts(manifest.schemaVersion)) {
      return SnapshotVerdict.rejected(
        SnapshotRejection.schemaUnsupported,
        'schema ${manifest.schemaVersion} > ${schemaPolicy.maxVersion}',
      );
    }
    if (manifest.generation < acceptedGeneration) {
      return SnapshotVerdict.rejected(
        SnapshotRejection.generationRollback,
        'generation ${manifest.generation} < accepted $acceptedGeneration',
      );
    }
    return _fetchFiles(
      manifest: manifest,
      fileUrlFor: fileUrlFor,
      mirrorId: mirrorId,
    );
  }

  SnapshotVerdict? _expiryIssue(ConfigManifest manifest, DateTime now) {
    final expiresAt = manifest.expiresAt;
    if (expiresAt == null) {
      return null;
    }
    final grace = schemaPolicy.graceForExpiry ?? Duration.zero;
    if (now.isAfter(expiresAt.add(grace))) {
      return SnapshotVerdict.rejected(
        SnapshotRejection.expired,
        'expired at ${expiresAt.toIso8601String()}',
      );
    }
    return null;
  }

  Future<SnapshotVerdict> _fetchFiles({
    required ConfigManifest manifest,
    required String Function(String name) fileUrlFor,
    required String mirrorId,
  }) async {
    final files = <String, List<int>>{};
    for (final entry in manifest.files.entries) {
      final name = entry.key;
      List<int> bytes;
      try {
        bytes = await _fetch(fileUrlFor(name));
      } on Object catch (error) {
        if (entry.value.required) {
          _logger.warning('mirror $mirrorId missing $name: $error');
          return SnapshotVerdict.rejected(
            SnapshotRejection.missingRequiredFile,
            name,
          );
        }
        continue;
      }
      if (sha256Hex(bytes) != entry.value.sha256) {
        return SnapshotVerdict.rejected(SnapshotRejection.hashMismatch, name);
      }
      files[name] = bytes;
    }
    return SnapshotVerdict.ok(
      VerifiedSnapshot(
        manifest: manifest,
        files: files,
        generation: manifest.generation,
      ),
    );
  }
}
