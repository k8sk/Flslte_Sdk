import 'dart:async';

import '../config/constants/remote_config_keys.dart';
import '../logging/sdk_logger.dart';
import '../network/api_endpoint.dart';
import '../network/api_endpoint_resolver.dart';
import '../network/probe_result.dart';
import '../network/switchable_endpoint_resolver.dart';
import '../network/transport_policy.dart';
import 'bootstrap_config.dart';
import 'config_fetcher.dart';
import 'config_signature.dart';
import 'config_snapshot.dart';
import 'remote_config_manager.dart';
import 'remote_config_resolver_preparer.dart';
import 'remote_config_source_factory.dart';
import 'remote_config_source_state.dart';

/// Restores verified config and refreshes mirrors after SDK startup.
class RemoteConfigSource {
  /// Creates a source from trusted bootstrap data and host transport hooks.
  RemoteConfigSource({
    required BootstrapConfig bootstrap,
    required List<ApiEndpoint> fallbackEndpoints,
    required String fallbackClusterId,
    required String panelType,
    required ConfigSnapshotStore store,
    required SdkLogger logger,
    required ConfigFetcher fetch,
    required HealthProbe probe,
    TransportPolicy transportPolicy = const TransportPolicy(),
    DateTime Function()? clock,
    String? builtInBaseUrl,
  }) : _bootstrapMirrors = RemoteConfigSourceFactory.normalizeMirrors(
         bootstrap.mirrors,
       ),
       _fallbackEndpoints = List<ApiEndpoint>.unmodifiable(fallbackEndpoints),
       _fallbackClusterId = fallbackClusterId,
       _panelType = panelType,
       _store = store,
       _logger = logger,
       _fetch = fetch,
       _verifier = ConfigSignatureVerifier(
         ConfigTrustStore(bootstrap.publicKeys),
       ),
       _probe = probe,
       _transportPolicy = transportPolicy,
       _maxSchemaVersion = bootstrap.maxSchemaVersion,
       _graceForExpiry = bootstrap.graceForExpiry,
       _fetchTimeout = bootstrap.fetchTimeout,
       _clock = clock ?? DateTime.now,
       _builtInBaseUrl = builtInBaseUrl;

  final List<String> _bootstrapMirrors;
  final List<ApiEndpoint> _fallbackEndpoints;
  final String _fallbackClusterId;
  final String _panelType;
  final ConfigSnapshotStore _store;
  final SdkLogger _logger;
  final ConfigFetcher _fetch;
  final ConfigSignatureVerifier _verifier;
  final HealthProbe _probe;
  final TransportPolicy _transportPolicy;
  final int _maxSchemaVersion;
  final Duration? _graceForExpiry;
  final Duration _fetchTimeout;
  final DateTime Function() _clock;
  final String? _builtInBaseUrl;

  RemoteConfigManager? _manager;
  SwitchableEndpointResolver? _resolver;
  RemoteConfigSourceState _state = RemoteConfigSourceState.fallback;
  Future<RemoteConfigSourceResult>? _loading;
  Future<RemoteConfigSourceResult>? _refreshing;
  RemoteConfigResolverPreparer? _preparer;
  bool _isDisposed = false;
  int _lastGeneration = 0;

  /// Active resolver, or `null` before loading completes.
  ApiEndpointResolver? get resolver => _resolver;

  /// State of the active configuration.
  RemoteConfigSourceState get state => _state;

  /// Configured mirrors. Remote documents cannot add mirrors.
  List<String> get mirrorRoots => _bootstrapMirrors;

  /// Active remote generation, or `0` when fallback is active.
  int get generation => _lastGeneration;

  /// Initializes fallback and cache, then starts a bounded background refresh.
  Future<RemoteConfigSourceResult> load() {
    if (_isDisposed) {
      return Future<RemoteConfigSourceResult>.value(_currentResult());
    }
    return _loading ??= _load();
  }

  /// Waits for a refresh and activates a validated snapshot when available.
  Future<RemoteConfigRefreshState> refresh() async {
    await load();
    final result = await _refreshAndApply();
    final refresh = result.refresh;
    if (refresh == null) {
      return RemoteConfigRefreshState.unavailable;
    }
    switch (refresh.outcome) {
      case RefreshOutcome.committed:
        return RemoteConfigRefreshState.updated;
      case RefreshOutcome.upToDate:
        return RemoteConfigRefreshState.unchanged;
      case RefreshOutcome.unavailable:
        return RemoteConfigRefreshState.unavailable;
      case RefreshOutcome.conflict:
        return RemoteConfigRefreshState.conflict;
      case RefreshOutcome.rejected:
        return RemoteConfigRefreshState.rejected;
    }
  }

  /// Releases the active resolver when the host tears down its SDK.
  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    final resolver = _resolver;
    _resolver = null;
    if (resolver != null) {
      await resolver.dispose();
    }
    await _preparer?.discard();
  }

  Future<RemoteConfigSourceResult> _load() async {
    final fallback = await _buildFallback();
    if (_isDisposed) {
      await fallback.dispose();
      return _currentResult();
    }
    _resolver = SwitchableEndpointResolver(fallback);
    _preparer = RemoteConfigResolverPreparer(
      fallbackClusterId: _fallbackClusterId,
      panelType: _panelType,
      probe: _probe,
      logger: _logger,
      transportPolicy: _transportPolicy,
      isDisposed: () => _isDisposed,
    );
    _manager = RemoteConfigSourceFactory.createManager(
      mirrors: _bootstrapMirrors,
      store: _store,
      logger: _logger,
      fetch: _fetch,
      verifier: _verifier,
      maxSchemaVersion: _maxSchemaVersion,
      graceForExpiry: _graceForExpiry,
      fetchTimeout: _fetchTimeout,
      clock: _clock,
      validateSnapshot: (snapshot) => _preparer!.prepare(snapshot),
    );
    if (_manager == null) {
      return _currentResult();
    }
    await _manager!.restoreCached();
    if (_isDisposed) {
      return _currentResult();
    }
    if (await _activateCached()) {
      _state = RemoteConfigSourceState.remote;
    }
    final result = _currentResult();
    unawaited(_refreshInBackground());
    return result;
  }

  Future<void> _refreshInBackground() async {
    try {
      await _refreshAndApply();
    } on Object catch (error, stackTrace) {
      _logger.warning('remote config refresh failed', error, stackTrace);
    }
  }

  Future<RemoteConfigSourceResult> _refreshAndApply() {
    final active = _refreshing;
    if (active != null) {
      return active;
    }
    final pending = _performRefresh();
    _refreshing = pending;
    return pending.whenComplete(() {
      if (identical(_refreshing, pending)) {
        _refreshing = null;
      }
    });
  }

  Future<RemoteConfigSourceResult> _performRefresh() async {
    if (_isDisposed) {
      return _currentResult();
    }
    final manager = _manager;
    if (manager == null) {
      return _currentResult(RefreshOutcome.unavailable);
    }
    late final RefreshResult refresh;
    try {
      refresh = await manager.refresh();
    } on Object catch (error, stackTrace) {
      await _preparer?.discard();
      Error.throwWithStackTrace(error, stackTrace);
    }
    if (_isDisposed) {
      return _currentResult();
    }
    final usable =
        refresh.outcome == RefreshOutcome.committed ||
        refresh.outcome == RefreshOutcome.upToDate;
    if (usable && await _activateCached()) {
      _state = RemoteConfigSourceState.remote;
    } else if (_state == RemoteConfigSourceState.remote) {
      _state = RemoteConfigSourceState.degraded;
    }
    await _preparer?.discard();
    return RemoteConfigSourceResult(
      state: _state,
      refresh: refresh,
      generation: _lastGeneration,
    );
  }

  RemoteConfigSourceResult _currentResult([RefreshOutcome? outcome]) =>
      RemoteConfigSourceResult(
        state: _state,
        refresh: outcome == null ? null : RefreshResult(outcome: outcome),
        generation: _lastGeneration,
      );

  Future<bool> _activateCached() async {
    final raw = _manager?.readText(RemoteConfigKeys.panelsFile);
    if (raw == null) {
      return false;
    }
    final activeGeneration = _manager?.activeGeneration;
    final next = await _preparer?.activate(raw, activeGeneration);
    if (next == null) {
      return false;
    }
    final resolver = _resolver;
    if (resolver == null) {
      await next.dispose();
      return false;
    }
    await resolver.replace(next);
    _lastGeneration = _manager?.activeGeneration ?? _lastGeneration;
    return true;
  }

  Future<ApiEndpointResolver> _buildFallback() {
    return RemoteConfigSourceFactory.createFallback(
      endpoints: _fallbackEndpoints,
      baseUrl: _builtInBaseUrl,
      clusterId: _fallbackClusterId,
      panelType: _panelType,
      probe: _probe,
      logger: _logger,
      transportPolicy: _transportPolicy,
    );
  }
}
