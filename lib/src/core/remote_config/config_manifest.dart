import 'dart:convert';

import 'jcs.dart';

/// One file described by an `index.json` manifest.
class ManifestFile {
  const ManifestFile({
    required this.version,
    required this.sha256,
    required this.required,
  });

  final int version;

  /// Lower-case hex digest of the file's bytes.
  final String sha256;

  /// When `true` the snapshot is only committed if this file verifies.
  final bool required;

  static ManifestFile? tryParse(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final version = raw['version'];
    final sha256 = raw['sha256'];
    if (version is! int || sha256 is! String) {
      return null;
    }
    return ManifestFile(
      version: version,
      sha256: sha256.toLowerCase(),
      required: raw['required'] == true,
    );
  }
}

/// The signature block of a manifest.
class ManifestSignature {
  const ManifestSignature({
    required this.algorithm,
    required this.keyId,
    required this.value,
  });

  final String algorithm;
  final String keyId;

  /// Base64 of the raw signature bytes.
  final String value;

  static ManifestSignature? tryParse(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final algorithm = raw['algorithm'];
    final keyId = raw['key_id'];
    final value = raw['value'];
    if (algorithm is! String || keyId is! String || value is! String) {
      return null;
    }
    return ManifestSignature(algorithm: algorithm, keyId: keyId, value: value);
  }
}

/// Parsed `index.json`.
///
/// Kept as a thin wrapper over the decoded map so the exact bytes the publisher
/// signed are recoverable: [signedBytes] re-canonicalises the body **without**
/// the `signature` member, which is the object the RFC 8785 + Ed25519 scheme
/// covers.
class ConfigManifest {
  ConfigManifest._(this._raw, this.generation, this.files, this.signature);

  final Map<String, dynamic> _raw;
  final int generation;
  final Map<String, ManifestFile> files;
  final ManifestSignature? signature;

  /// `schema_version` the manifest was written against.
  int get schemaVersion => _int('schema_version', 0);

  String? get releaseId => _string('release_id');

  DateTime? get publishedAt => _date('published_at');
  DateTime? get expiresAt => _date('expires_at');

  /// Canonical bytes the signature must cover: the document minus `signature`.
  List<int> get signedBytes => Jcs.canonicalBytes(_withoutSignature());

  /// Decodes [bytes] as a manifest, or returns `null` when it is not one.
  static ConfigManifest? tryParse(List<int> bytes) {
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) {
      return null;
    }
    final generation = decoded['generation'];
    if (generation is! int) {
      return null;
    }
    final rawFiles = decoded['files'];
    final files = <String, ManifestFile>{};
    if (rawFiles is Map) {
      for (final entry in rawFiles.entries) {
        final parsed = ManifestFile.tryParse(entry.value);
        if (parsed == null) {
          return null;
        }
        files[entry.key.toString()] = parsed;
      }
    }
    return ConfigManifest._(
      decoded,
      generation,
      files,
      ManifestSignature.tryParse(decoded['signature']),
    );
  }

  Map<String, dynamic> _withoutSignature() {
    final copy = Map<String, dynamic>.of(_raw);
    copy.remove('signature');
    return copy;
  }

  int _int(String key, int fallback) {
    final value = _raw[key];
    return value is int ? value : fallback;
  }

  String? _string(String key) {
    final value = _raw[key];
    return value is String ? value : null;
  }

  DateTime? _date(String key) {
    final value = _raw[key];
    if (value is! String) {
      return null;
    }
    return DateTime.tryParse(value)?.toUtc();
  }
}
