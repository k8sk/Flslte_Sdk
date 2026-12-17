import 'dart:async';

import '../config/constants/network_constants.dart';
import '../error/flslte_exception.dart';
import '../logging/sdk_logger.dart';
import 'api_endpoint.dart';
import 'api_endpoint_resolver.dart';
import 'endpoint_diagnostics.dart';
import 'endpoint_health.dart';
import 'endpoint_health_checker.dart';
import 'endpoint_selector.dart';
import 'probe_verdict.dart';
import 'transport_classifier.dart';
import 'transport_policy.dart';

/// Default resolver: a fixed cluster of endpoints, probed on a timer.
///
/// Only endpoints whose `clusterId` matches [clusterId] and whose address has a
/// valid http(s) origin are kept, so a malformed configuration is dropped at
/// construction rather than becoming a token destination.
class ConfigEndpointResolver implements ApiEndpointResolver {
  ConfigEndpointResolver({
    required List<ApiEndpoint> endpoints,
    required String clusterId,
    required EndpointHealthChecker checker,
    required SdkLogger logger,
    EndpointSelector selector = const EndpointSelector(),
    Duration probeInterval = NetworkConstants.probeInterval,
    TransportPolicy transportPolicy = const TransportPolicy(),
    bool probeOnInitialize = true,
  }) : _clusterId = clusterId,
       _checker = checker,
       _logger = logger,
       _selector = selector,
       _probeInterval = probeInterval,
       _probeOnInitialize = probeOnInitialize,
       _endpoints = endpoints
           .where(
             (e) =>
                 e.clusterId == clusterId && e.isPermittedBy(transportPolicy),
           )
           .toList(growable: false) {
    for (final endpoint in _endpoints) {
      _health[endpoint.id] = _checker.newHealth();
    }
    final dropped = endpoints.length - _endpoints.length;
    if (dropped > 0) {
      _logger.warning(
        'dropped $dropped endpoint(s) that are invalid, in another cluster, '
        'or not permitted by the transport policy',
      );
    }
  }

  final String _clusterId;
  final EndpointHealthChecker _checker;
  final SdkLogger _logger;
  final EndpointSelector _selector;
  final Duration _probeInterval;
  final bool _probeOnInitialize;
  final List<ApiEndpoint> _endpoints;
  final Map<String, EndpointHealth> _health = <String, EndpointHealth>{};

  final StreamController<ApiEndpoint> _controller =
      StreamController<ApiEndpoint>.broadcast();

  ApiEndpoint? _current;
  Timer? _timer;
  bool _sweeping = false;
  bool _disposed = false;

  /// Endpoints kept after cluster and origin validation.
  List<ApiEndpoint> get endpoints => _endpoints;

  @override
  List<ApiEndpoint> get knownEndpoints => _endpoints;

  @override
  ApiEndpoint? get current => _current;

  @override
  Stream<ApiEndpoint> get currentStream => _controller.stream;

  @override
  Future<void> initialize() async {
    if (_endpoints.isEmpty) {
      _logger.warning(
        'endpoint resolver has no valid endpoint for $_clusterId',
      );
      return;
    }
    // Health checking may be disabled entirely; then there is no start-up
    // sweep either, and selection rests on the configured priority alone.
    if (_probeOnInitialize) {
      await _sweep();
    } else {
      _reselect();
    }
    _startTimer();
  }

  @override
  Future<void> refreshHealth() => _sweep();

  /// Moves traffic off the current endpoint without recording a failure.
  ///
  /// The HTTP layer reports each failed attempt through [recordFailure] before
  /// asking to move, so counting here again would double-count one failure and
  /// trip the circuit breaker at half the configured threshold. The moved-from
  /// node keeps whatever health its recorded failures earned; the selector then
  /// simply prefers another node because this one is excluded.
  @override
  Future<void> forceFailover() async {
    final current = _current;
    if (current == null) {
      await _sweep();
      return;
    }
    final movedFrom = current.id;
    final next = _selector.select(
      endpoints: _endpoints,
      health: _health,
      currentId: null,
      exclude: <String>{movedFrom},
    );
    if (next == null) {
      // Nothing else is selectable; staying is the only option.
      _logger.warning(
        'no alternative endpoint to fail over to for $_clusterId',
      );
      return;
    }
    _logger.info('failover from $movedFrom to ${next.id} (${next.baseUrl})');
    _current = next;
    if (!_controller.isClosed) {
      _controller.add(next);
    }
  }

  /// Records a request-level failure and reselects when it changes the pick.
  ///
  /// The [error] is classified so a 4xx leaves the node's health alone while a
  /// transport fault or 5xx counts against it, matching how a probe would move
  /// the same endpoint. Called by the HTTP layer once it is wired in.
  @override
  void reportFailure(String endpointId, FlslteException error) =>
      recordFailure(endpointId, error);

  void recordFailure(String endpointId, FlslteException error) {
    final verdict = TransportClassifier.classify(error);
    if (verdict == ProbeVerdict.neutral) {
      return;
    }
    final health = _health[endpointId];
    if (health == null) {
      return;
    }
    final reason = error.statusCode == null
        ? error.runtimeType.toString()
        : 'status ${error.statusCode}';
    health.observe(verdict, DateTime.now());
    health.lastReason = reason;
    _logger.debug('request failure on $endpointId: $reason (${verdict.name})');
    _reselect();
  }

  @override
  Future<EndpointDiagnostics> diagnostics() async => EndpointDiagnostics(
    clusterId: _clusterId,
    currentId: _current?.id,
    generatedAt: DateTime.now(),
    endpoints: <EndpointDiagnostic>[
      for (final endpoint in _endpoints)
        EndpointDiagnostic.of(
          id: endpoint.id,
          baseUrl: endpoint.baseUrl,
          priority: endpoint.priority,
          health: _health[endpoint.id] ?? EndpointHealth(),
        ),
    ],
  );

  @override
  Future<void> dispose() async {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    await _controller.close();
  }

  Future<void> _sweep() async {
    if (_sweeping || _disposed || _endpoints.isEmpty) {
      return;
    }
    _sweeping = true;
    try {
      await _checker.sweep(_endpoints, _health, DateTime.now());
      _reselect();
    } finally {
      _sweeping = false;
    }
  }

  void _reselect() {
    final next = _selector.select(
      endpoints: _endpoints,
      health: _health,
      currentId: _current?.id,
    );
    if (next == null) {
      if (_current != null) {
        _logger.warning('every endpoint is unavailable for $_clusterId');
      }
      _current = null;
      return;
    }
    if (next.id != _current?.id) {
      _logger.info('endpoint switched to ${next.id} (${next.baseUrl})');
      _current = next;
      if (!_controller.isClosed) {
        _controller.add(next);
      }
    }
  }

  void _startTimer() {
    if (_probeInterval <= Duration.zero) {
      return;
    }
    _timer = Timer.periodic(_probeInterval, (_) => _sweep());
  }
}
