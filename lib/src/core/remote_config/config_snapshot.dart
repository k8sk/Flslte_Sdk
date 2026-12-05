import 'dart:convert';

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
    'generation': snapshot.generation,
    'release_id': snapshot.manifest.releaseId,
    'published_at': snapshot.manifest.publishedAt?.toIso8601String(),
    'files': <String, dynamic>{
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
      final raw = decoded['files'];
      if (raw is! Map) {
        return null;
      }
      return <String, List<int>>{
        for (final entry in raw.entries)
          entry.key.toString(): base64Decode(entry.value as String),
      };
    } on FormatException {
      return null;
    }
  }

  /// Generation recorded in a stored document, or `null`.
  int? decodeGeneration(String source) {
    try {
      final decoded = jsonDecode(source);
      return decoded is Map && decoded['generation'] is int
          ? decoded['generation'] as int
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
