import 'dart:convert';

import '../error/flslte_exception.dart';
import '../logging/sdk_logger.dart';
import '../remote_config/config_fetcher.dart';
import 'app_update_info.dart';
import 'app_version.dart';
import 'download_manager.dart';
import 'package_verifier.dart';
import 'update_checker.dart';

/// Coordinates the update flow: read the published document, decide, download
/// and verify.
///
/// The document is expected to have passed the same signed-config pipeline as
/// the rest of the remote configuration; this class only parses and acts on it,
/// so it never trusts a URL or digest that did not come through that path.
class UpdateManager {
  UpdateManager({
    required ConfigFetcher fetch,
    required SdkLogger logger,
    PackageVerifier verifier = const DenyAllPackageVerifier(),
    UpdateChecker checker = const UpdateChecker(),
  }) : _logger = logger,
       _checker = checker,
       _downloads = DownloadManager(fetch: fetch, verifier: verifier);

  final SdkLogger _logger;
  final UpdateChecker _checker;
  final DownloadManager _downloads;

  /// Parses `app_update.json` bytes into [AppUpdateInfo].
  ///
  /// Returns `null` for a malformed document instead of throwing, so a bad
  /// publish cannot crash startup.
  AppUpdateInfo? parseUpdateDocument(List<int> bytes) {
    try {
      return AppUpdateInfo.tryFromJson(jsonDecode(utf8.decode(bytes)));
    } on FormatException {
      _logger.warning('app_update.json is not valid json');
      return null;
    }
  }

  /// Decides whether [installed] should update from [documents].
  UpdateDecision decide({
    required AppVersion? installed,
    required AppUpdateInfo? info,
  }) => _checker.evaluate(installed: installed, info: info);

  /// Downloads and verifies the artifact for [platform].
  ///
  /// Throws [UpdateException] when the release has no artifact for the
  /// platform, or when integrity or signature checks fail.
  Future<VerifiedPackage> download({
    required AppUpdateInfo info,
    required String platform,
  }) async {
    final artifact = info.artifactFor(platform);
    if (artifact == null) {
      throw UpdateException(
        'release ${info.version} has no $platform artifact',
      );
    }
    return _downloads.download(artifact);
  }
}
