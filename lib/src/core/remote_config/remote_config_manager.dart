import 'dart:async';
import 'dart:convert';

import '../logging/sdk_logger.dart';
import 'config_fetcher.dart';
import 'config_manifest.dart';
import 'config_mirror.dart';
import 'config_snapshot.dart';
import 'config_validator.dart';
import 'snapshot_agreement.dart';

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

  /// The signed snapshot failed a host-specific semantic check.
  rejected,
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
    Set<String> requiredFiles = const <String>{},
    Future<bool> Function(VerifiedSnapshot snapshot)? validateSnapshot,
    ConfigFetcher? fetch,
    DateTime Function()? clock,
  }) : _mirrors = List<ConfigMirror>.unmodifiable(mirrors),
       _validator = validator,
       _store = store,
       _logger = logger,
       _requiredFiles = Set<String>.unmodifiable(requiredFiles),
       _validateSnapshot = validateSnapshot,
       _fetch = fetch,
       _clock = clock ?? DateTime.now;
  final List<ConfigMirror> _mirrors;
  final ConfigValidator _validator;
  final ConfigSnapshotStore _store;
  final SdkLogger _logger;
  final Set<String> _requiredFiles;
  final Future<bool> Function(VerifiedSnapshot snapshot)? _validateSnapshot;
  final ConfigFetcher? _fetch;
  final DateTime Function() _clock;

  /// Files of the currently active snapshot, or `null` before any is loaded.
  Map<String, List<int>>? _active;
  VerifiedSnapshot? _activeSnapshot;
  int _activeGeneration = 0;

  Map<String, List<int>>? get activeFiles => _active;

  int get activeGeneration => _activeGeneration;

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
    await restoreCached();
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
    if (!SnapshotAgreement.agrees(peers)) {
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
      if (_activeSnapshot == null || _activeGeneration != accepted) {
        if (!await _isSnapshotUsable(highest)) {
          return RefreshResult(
            outcome: RefreshOutcome.rejected,
            generation: highest.generation,
            rejections: rejections,
          );
        }
        await _commit(highest);
        return RefreshResult(
          outcome: RefreshOutcome.committed,
          snapshot: highest,
          generation: highest.generation,
          rejections: rejections,
        );
      }
      if (!SnapshotAgreement.agrees(<VerifiedSnapshot>[
        _activeSnapshot!,
        highest,
      ])) {
        return RefreshResult(
          outcome: RefreshOutcome.conflict,
          generation: highest.generation,
          rejections: rejections,
        );
      }
      _activeGeneration = accepted;
      return RefreshResult(
        outcome: RefreshOutcome.upToDate,
        generation: highest.generation,
        rejections: rejections,
      );
    }

    if (!await _isSnapshotUsable(highest)) {
      return RefreshResult(
        outcome: RefreshOutcome.rejected,
        generation: highest.generation,
        rejections: rejections,
      );
    }
    await _commit(highest);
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
    final encoded = await _store.readEncodedSnapshot();
    final accepted = await _store.readAcceptedGeneration();
    final parsed = encoded == null
        ? null
        : const SnapshotCodec().decodeSnapshot(encoded);
    final verified = parsed == null
        ? null
        : await _validator.validateCached(
            snapshot: parsed,
            acceptedGeneration: accepted,
            now: _clock(),
          );
    _active = verified?.files;
    _activeSnapshot = verified;
    _activeGeneration = verified?.generation ?? 0;
  }

  Future<void> _commit(VerifiedSnapshot snapshot) async {
    await _store.commit(
      const SnapshotCodec().encode(snapshot),
      snapshot.generation,
    );
    _active = snapshot.files;
    _activeSnapshot = snapshot;
    _activeGeneration = snapshot.generation;
  }

  Future<bool> _isSnapshotUsable(VerifiedSnapshot snapshot) async =>
      _validateSnapshot == null || await _validateSnapshot(snapshot);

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
      if (_requiredFiles.any(
        (name) => manifest.files[name]?.required != true,
      )) {
        return _Candidate.rejected(
          mirror.id,
          SnapshotRejection.missingRequiredFile,
        );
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
}

class _Candidate {
  _Candidate.ok(this.mirrorId, this.snapshot) : rejection = null;

  _Candidate.rejected(this.mirrorId, this.rejection) : snapshot = null;

  final String mirrorId;
  final VerifiedSnapshot? snapshot;
  final SnapshotRejection? rejection;
}
