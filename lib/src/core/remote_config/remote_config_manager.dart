import 'dart:async';
import 'dart:convert';

import '../logging/sdk_logger.dart';
import 'config_fetcher.dart';
import 'config_manifest.dart';
import 'config_mirror.dart';
import 'config_signature.dart';
import 'config_snapshot.dart';
import 'config_validator.dart';

/// What a completed refresh did.
enum RefreshOutcome {
  /// A newer generation was validated and committed.
  committed,

  /// Every mirror offered the generation already on disk.
  upToDate,

  /// No mirror produced a valid manifest.
  unavailable,

  /// Two mirrors published different content for one generation.
  conflict,
}

/// Result of one refresh, including per-mirror detail for diagnostics.
class RefreshResult {
  const RefreshResult({
    required this.outcome,
    this.snapshot,
    this.generation,
    this.rejections = const <String, SnapshotRejection>{},
  });

  final RefreshOutcome outcome;
  final VerifiedSnapshot? snapshot;
  final int? generation;

  /// Rejection reason per mirror id, when it failed.
  final Map<String, SnapshotRejection> rejections;

  bool get isCommitted => outcome == RefreshOutcome.committed;
}

/// Loads remote configuration from several mirrors and commits one snapshot.
///
/// Mirrors are fetched concurrently and every manifest is validated on its own.
/// The highest valid generation wins; when two mirrors publish the same
/// generation with different bytes, that generation is refused outright rather
/// than letting whichever arrived first define the config.
class RemoteConfigManager {
  RemoteConfigManager({
    required List<ConfigMirror> mirrors,
    required ConfigValidator validator,
    required ConfigSnapshotStore store,
    required SdkLogger logger,
    ConfigFetcher? fetch,
    DateTime Function()? clock,
  }) : _mirrors = List<ConfigMirror>.unmodifiable(mirrors),
       _validator = validator,
       _store = store,
       _logger = logger,
       _fetch = fetch,
       _clock = clock ?? DateTime.now;

  final List<ConfigMirror> _mirrors;
  final ConfigValidator _validator;
  final ConfigSnapshotStore _store;
  final SdkLogger _logger;
  final ConfigFetcher? _fetch;
  final DateTime Function() _clock;

  /// Files of the currently active snapshot, or `null` before any is loaded.
  Map<String, List<int>>? _active;

  Map<String, List<int>>? get activeFiles => _active;

  /// A decoded file from the active snapshot.
  String? readText(String name) {
    final bytes = _active?[name];
    return bytes == null ? null : utf8.decode(bytes);
  }

  /// Runs one refresh cycle.
  Future<RefreshResult> refresh() async {
    if (_mirrors.isEmpty) {
      return const RefreshResult(outcome: RefreshOutcome.unavailable);
    }
    final accepted = await _store.readAcceptedGeneration();
    final now = _clock();

    final candidates = await Future.wait(
      _mirrors.map((mirror) => _evaluate(mirror, accepted, now)),
    );

    final rejections = <String, SnapshotRejection>{};
    final valid = <VerifiedSnapshot>[];
    for (final candidate in candidates) {
      final rejection = candidate.rejection;
      if (rejection != null) {
        rejections[candidate.mirrorId] = rejection;
        continue;
      }
      final snapshot = candidate.snapshot!;
      valid.add(snapshot);
    }

    if (valid.isEmpty) {
      _logger.warning('no usable config mirror; keeping $accepted');
      return RefreshResult(
        outcome: RefreshOutcome.unavailable,
        rejections: rejections,
      );
    }

    final highest = valid.reduce(
      (a, b) => a.generation >= b.generation ? a : b,
    );
    final peers = valid.where((s) => s.generation == highest.generation);
    if (!_agrees(peers)) {
      _logger.error(
        'generation ${highest.generation} published inconsistently; refusing it',
      );
      return RefreshResult(
        outcome: RefreshOutcome.conflict,
        generation: highest.generation,
        rejections: rejections,
      );
    }

    if (highest.generation <= accepted) {
      _active = await _store.readCommitted();
      return RefreshResult(
        outcome: RefreshOutcome.upToDate,
        generation: highest.generation,
        rejections: rejections,
      );
    }

    await _store.commit(
      const SnapshotCodec().encode(highest),
      highest.generation,
    );
    _active = highest.files;
    _logger.info('committed config generation ${highest.generation}');
    return RefreshResult(
      outcome: RefreshOutcome.committed,
      snapshot: highest,
      generation: highest.generation,
      rejections: rejections,
    );
  }

  /// Loads the last committed snapshot without touching the network.
  Future<void> restoreCached() async {
    _active = await _store.readCommitted();
  }

  Future<_Candidate> _evaluate(
    ConfigMirror mirror,
    int accepted,
    DateTime now,
  ) async {
    try {
      final bytes = await _fetchBytes(mirror.indexUrl());
      final manifest = ConfigManifest.tryParse(bytes);
      if (manifest == null) {
        return _Candidate.rejected(mirror.id, SnapshotRejection.hashMismatch);
      }
      final verdict = await _validator.validate(
        manifest: manifest,
        mirrorId: mirror.id,
        acceptedGeneration: accepted,
        fileUrlFor: mirror.fileUrl,
        now: now,
      );
      if (!verdict.isOk) {
        return _Candidate.rejected(mirror.id, verdict.rejection!);
      }
      return _Candidate.ok(mirror.id, verdict.snapshot!);
    } on Object catch (error) {
      _logger.debug('mirror ${mirror.id} failed: $error');
      return _Candidate.rejected(mirror.id, SnapshotRejection.hashMismatch);
    }
  }

  Future<List<int>> _fetchBytes(String url) {
    final fetch = _fetch;
    if (fetch == null) {
      throw StateError('RemoteConfigManager needs a fetcher');
    }
    return fetch(url);
  }

  /// Whether every peer publishing this generation agrees on its content.
  static bool _agrees(Iterable<VerifiedSnapshot> peers) {
    final list = peers.toList();
    if (list.length <= 1) {
      return true;
    }
    final first = _fingerprint(list.first);
    return list.every((s) => _fingerprint(s) == first);
  }

  static String _fingerprint(VerifiedSnapshot snapshot) {
    final names = snapshot.files.keys.toList()..sort();
    return names
        .map((name) => '$name:${sha256Hex(snapshot.files[name]!)}')
        .join('|');
  }
}

class _Candidate {
  _Candidate.ok(this.mirrorId, this.snapshot) : rejection = null;

  _Candidate.rejected(this.mirrorId, this.rejection) : snapshot = null;

  final String mirrorId;
  final VerifiedSnapshot? snapshot;
  final SnapshotRejection? rejection;
}
