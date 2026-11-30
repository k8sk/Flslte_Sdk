import '../utils/json_read.dart';
import 'app_version.dart';

/// One platform's download for a release.
class UpdateArtifact {
  const UpdateArtifact({
    required this.platform,
    required this.url,
    this.sha256,
    this.sizeBytes,
  });

  /// `android`, `windows`, `macos`, `ios`, `linux`.
  final String platform;
  final String url;

  /// Lower-case hex digest of the installer, or `null` when not published.
  ///
  /// This proves the download arrived intact. It is **not** a substitute for
  /// verifying the installer's own signature; see `PackageVerifier`.
  final String? sha256;

  final int? sizeBytes;

  static UpdateArtifact? tryParse(String platform, Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final url = raw['url'];
    if (url is! String || url.isEmpty) {
      return null;
    }
    final sha = raw['sha256'];
    final size = raw['size_bytes'];
    return UpdateArtifact(
      platform: platform,
      url: url,
      sha256: sha is String && sha.isNotEmpty ? sha.toLowerCase() : null,
      sizeBytes: size is int && size > 0 ? size : null,
    );
  }
}

/// Parsed `app_update.json`.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.versionCode,
    required this.minimumSupportedVersion,
    required this.forceUpdate,
    required this.releaseNotes,
    required this.artifacts,
  });

  final AppVersion version;

  /// Monotonic integer the platform stores; compared when [version] ties.
  final int versionCode;

  /// Below this the client must update before it can be used.
  final AppVersion? minimumSupportedVersion;

  /// Publisher's preference; [UpdateChecker] may still force past it.
  final bool forceUpdate;

  final String releaseNotes;

  /// Downloads keyed by platform name.
  final Map<String, UpdateArtifact> artifacts;

  /// Parses [json], or returns `null` when it is not a usable update document.
  static AppUpdateInfo? tryFromJson(Object? json) {
    final map = JsonRead.asMap(json);
    if (map == null) {
      return null;
    }
    final version = AppVersion.tryParse(JsonRead.text(map['version']));
    if (version == null) {
      return null;
    }
    final minimum = AppVersion.tryParse(
      JsonRead.text(map['minimum_supported_version']),
    );
    return AppUpdateInfo(
      version: version,
      versionCode: JsonRead.integer(map['version_code']),
      minimumSupportedVersion: minimum,
      forceUpdate: JsonRead.boolean(map['force_update']),
      releaseNotes: JsonRead.text(map['release_notes']),
      artifacts: _artifacts(map['platforms']),
    );
  }

  static Map<String, UpdateArtifact> _artifacts(Object? raw) {
    final map = JsonRead.asMap(raw);
    if (map == null) {
      return const <String, UpdateArtifact>{};
    }
    final out = <String, UpdateArtifact>{};
    for (final entry in map.entries) {
      final artifact = UpdateArtifact.tryParse(entry.key, entry.value);
      if (artifact != null) {
        out[entry.key] = artifact;
      }
    }
    return out;
  }

  UpdateArtifact? artifactFor(String platform) => artifacts[platform];
}
