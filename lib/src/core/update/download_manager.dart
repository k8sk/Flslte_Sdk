import '../error/flslte_exception.dart';
import '../remote_config/config_fetcher.dart';
import '../remote_config/config_signature.dart';
import 'app_update_info.dart';
import 'package_verifier.dart';

/// Result of a successful download: bytes that passed integrity **and**
/// platform signature checks.
class VerifiedPackage {
  const VerifiedPackage({required this.artifact, required this.bytes});

  final UpdateArtifact artifact;
  final List<int> bytes;

  int get sizeBytes => bytes.length;
}

/// Downloads an installer and verifies it before returning.
///
/// Two checks run in order and both must pass:
/// 1. SHA-256 matches the manifest, proving the download is the one published;
/// 2. [PackageVerifier] confirms the installer's own signature.
///
/// A manifest entry without a SHA-256 is refused rather than downloaded
/// unverified, so a malformed `app_update.json` cannot downgrade the check.
class DownloadManager {
  DownloadManager({
    required ConfigFetcher fetch,
    this.verifier = const DenyAllPackageVerifier(),
  }) : _fetch = fetch;

  final ConfigFetcher _fetch;
  final PackageVerifier verifier;

  /// Fetches and verifies [artifact].
  ///
  /// Throws [UpdateException] on any failure; never returns unverified bytes.
  Future<VerifiedPackage> download(UpdateArtifact artifact) async {
    final expected = artifact.sha256;
    if (expected == null || expected.isEmpty) {
      throw const UpdateException(
        'installer has no published sha256; refusing to download unverified',
      );
    }
    final bytes = await _fetch(artifact.url);

    final actual = sha256Hex(bytes);
    if (actual != expected) {
      throw UpdateException(
        'installer hash mismatch: expected $expected, got $actual',
      );
    }

    final size = artifact.sizeBytes;
    if (size != null && bytes.length != size) {
      throw UpdateException(
        'installer size mismatch: expected $size, got ${bytes.length}',
      );
    }

    if (!await verifier.verify(
      platform: artifact.platform,
      packageBytes: bytes,
    )) {
      throw UpdateException(
        'installer signature not accepted for ${artifact.platform}',
      );
    }
    return VerifiedPackage(artifact: artifact, bytes: bytes);
  }
}
