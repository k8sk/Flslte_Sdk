/// Platform-level check on a downloaded installer.
///
/// Android verifies the APK signing certificate; Windows verifies Authenticode;
/// macOS verifies the notarised signature. A SHA-256 from `app_update.json`
/// proves the bytes arrived intact, but it is served by the same publisher that
/// wrote the manifest, so it cannot prove the installer is authentic. That is
/// why the SDK never installs on a hash match alone.
///
/// The concrete implementation depends on a platform channel or an external
/// verifier, so the host supplies it. Returning `false` rejects the package.
abstract interface class PackageVerifier {
  /// `true` only when [packageBytes] carries a valid publisher signature for
  /// [platform].
  Future<bool> verify({
    required String platform,
    required List<int> packageBytes,
  });
}

/// Verifier that rejects everything.
///
/// The default, so a host that has not wired platform verification cannot
/// silently install an unverified package. Installability must be granted
/// explicitly, never inherited by omission.
class DenyAllPackageVerifier implements PackageVerifier {
  const DenyAllPackageVerifier();

  @override
  Future<bool> verify({
    required String platform,
    required List<int> packageBytes,
  }) async => false;
}
