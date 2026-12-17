import 'dart:convert';

import '../config/constants/remote_config_keys.dart';
import 'config_manifest.dart';

/// A manifest + the bytes of every file it names, before or after commit.
class VerifiedSnapshot {
  const VerifiedSnapshot({
    required this.manifest,
    required this.files,
    required this.generation,
  });

  final ConfigManifest manifest;

  /// File name to verified bytes.
  final Map<String, List<int>> files;

  final int generation;
}

/// Serialises a snapshot's files as one JSON document.
///
/// Storing every file in a single value is what makes the commit atomic: there
/// is one write, so a crash cannot leave new and old files mixed together.
class SnapshotCodec {
  const SnapshotCodec();

  String encode(VerifiedSnapshot snapshot) => jsonEncode(<String, dynamic>{
    RemoteConfigKeys.generation: snapshot.generation,
    RemoteConfigKeys.manifest: snapshot.manifest.toJson(),
    RemoteConfigKeys.releaseId: snapshot.manifest.releaseId,
    RemoteConfigKeys.publishedAt: snapshot.manifest.publishedAt
        ?.toIso8601String(),
    RemoteConfigKeys.files: <String, dynamic>{
      for (final entry in snapshot.files.entries)
        entry.key: base64Encode(entry.value),
    },
  });

  /// File bytes from a stored document, or `null` when it is unreadable.
  Map<String, List<int>>? decodeFiles(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map) {
        return null;
      }
      final raw = decoded[RemoteConfigKeys.files];
      if (raw is! Map) {
        return null;
      }
      return <String, List<int>>{
        for (final entry in raw.entries)
          entry.key.toString(): base64Decode(entry.value as String),
      };
    } on Object {
      return null;
    }
  }

  /// Decodes the manifest and files stored in one snapshot value.
  VerifiedSnapshot? decodeSnapshot(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map || decoded[RemoteConfigKeys.manifest] is! Map) {
        return null;
      }
      final manifest = ConfigManifest.tryParse(
        utf8.encode(jsonEncode(decoded[RemoteConfigKeys.manifest])),
      );
      final generation = decoded[RemoteConfigKeys.generation];
      final files = decodeFiles(source);
      if (manifest == null ||
          generation is! int ||
          generation != manifest.generation ||
          files == null) {
        return null;
      }
      return VerifiedSnapshot(
        manifest: manifest,
        files: files,
        generation: generation,
      );
    } on FormatException {
      return null;
    }
  }

  /// Generation recorded in a stored document, or `null`.
  int? decodeGeneration(String source) {
    try {
      final decoded = jsonDecode(source);
      return decoded is Map && decoded[RemoteConfigKeys.generation] is int
          ? decoded[RemoteConfigKeys.generation] as int
          : null;
    } on FormatException {
      return null;
    }
  }
}

/// Persists the last committed snapshot and the highest generation accepted.
///
/// Implementations must make [commit] a single indivisible write.
abstract interface class ConfigSnapshotStore {
  /// Highest generation this device has committed; 0 when none.
  Future<int> readAcceptedGeneration();

  /// Files of the last committed snapshot, or `null`.
  Future<Map<String, List<int>>?> readCommitted();

  /// Encoded manifest and files for signature verification, or `null`.
  Future<String?> readEncodedSnapshot();

  /// Stores [encodedSnapshot] and records [generation] as accepted.
  Future<void> commit(String encodedSnapshot, int generation);

  Future<void> clear();
}

/// Store kept in memory; used by tests and by a host that persists elsewhere.
class MemorySnapshotStore implements ConfigSnapshotStore {
  String? _committed;
  String? _staged;
  int _generation = 0;

  @override
  Future<int> readAcceptedGeneration() async => _generation;

  @override
  Future<Map<String, List<int>>?> readCommitted() async {
    final committed = _committed;
    return committed == null
        ? null
        : const SnapshotCodec().decodeFiles(committed);
  }

  @override
  Future<String?> readEncodedSnapshot() async => _committed;

  /// Writes to the staging slot first, then promotes, mimicking an atomic
  /// rename so a mid-write failure leaves the previous snapshot intact.
  @override
  Future<void> commit(String encodedSnapshot, int generation) async {
    _staged = encodedSnapshot;
    _committed = _staged;
    _staged = null;
    _generation = generation;
  }

  @override
  Future<void> clear() async {
    _committed = null;
    _staged = null;
    _generation = 0;
  }
}
