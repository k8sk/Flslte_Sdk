import 'remote_config_manager.dart';

/// Source state after loading or refreshing configuration.
enum RemoteConfigSourceState {
  /// A verified remote snapshot is active.
  remote,

  /// A built-in endpoint is active.
  fallback,

  /// Refresh failed; the last active remote snapshot remains usable.
  degraded,
}

/// State and refresh result returned by the source.
class RemoteConfigSourceResult {
  const RemoteConfigSourceResult({
    required this.state,
    required this.refresh,
    required this.generation,
  });

  final RemoteConfigSourceState state;
  final RefreshResult? refresh;
  final int generation;

  bool get isRemote =>
      state != RemoteConfigSourceState.fallback && generation > 0;
}

/// Result of a remote configuration refresh.
enum RemoteConfigRefreshState {
  /// A verified snapshot was activated.
  updated,

  /// The active snapshot is current.
  unchanged,

  /// No usable mirror answered.
  unavailable,

  /// Mirrors published different content for one generation.
  conflict,

  /// A signed snapshot failed panel or health validation.
  rejected,
}
