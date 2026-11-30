import 'dart:async';

import '../config/constants/network_constants.dart';
import '../logging/sdk_logger.dart';
import 'api_endpoint.dart';
import 'concurrency.dart';
import 'endpoint_health.dart';
import 'endpoint_state.dart';
import 'probe_result.dart';
import 'probe_verdict.dart';

/// Schedules health probes and folds their outcomes into endpoint health.
///
/// The actual network call is a [HealthProbe] so the checker never depends on
/// the HTTP stack; that keeps the probe path swappable during integration and
/// lets the tests drive it without a socket.
class EndpointHealthChecker {
  EndpointHealthChecker({
    required HealthProbe probe,
    required SdkLogger logger,
    Duration timeout = NetworkConstants.probeTimeout,
    int maxConcurrent = NetworkConstants.maxConcurrentProbes,
  }) : _probe = probe,
       _logger = logger,
       _timeout = timeout,
       _maxConcurrent = maxConcurrent;

  final HealthProbe _probe;
  final SdkLogger _logger;
  final Duration _timeout;
  final int _maxConcurrent;

  /// Probes every endpoint and returns the health after the sweep.
  ///
  /// Endpoints that are [EndpointState.open] but still cooling down are skipped;
  /// one that passed its cooldown is probed as a trial and, on success, returns
  /// to rotation. A probe that times out counts as a transport fault.
  Future<Map<String, EndpointHealth>> sweep(
    List<ApiEndpoint> endpoints,
    Map<String, EndpointHealth> current,
    DateTime now,
  ) async {
    final targets = <ApiEndpoint>[];
    for (final endpoint in endpoints) {
      final health = current[endpoint.id];
      if (health == null || _shouldProbe(health, now)) {
        targets.add(endpoint);
      }
    }
    if (targets.isEmpty) {
      return current;
    }

    final results = await runLimited<ProbeResult?>(
      <Future<ProbeResult?> Function()>[
        for (final endpoint in targets) () => _probeOne(endpoint, current, now),
      ],
      _maxConcurrent,
    );

    for (var i = 0; i < targets.length; i++) {
      final result = results[i];
      if (result == null) {
        continue;
      }
      final endpoint = targets[i];
      final health = current.putIfAbsent(endpoint.id, EndpointHealth.new);
      if (health.state == EndpointState.open) {
        health.state = EndpointState.halfOpen;
      }
      health.observe(result.verdict, now, latency: result.latencyMillis);
      _logger.debug(
        'probe ${endpoint.id}: ${result.verdict.name} '
        '-> ${health.state.name}',
      );
    }
    return current;
  }

  bool _shouldProbe(EndpointHealth health, DateTime now) {
    switch (health.state) {
      case EndpointState.open:
        return health.readyForTrial(now);
      case EndpointState.unhealthy:
      case EndpointState.unknown:
      case EndpointState.healthy:
      case EndpointState.degraded:
      case EndpointState.checking:
      case EndpointState.halfOpen:
        return true;
    }
  }

  Future<ProbeResult?> _probeOne(
    ApiEndpoint endpoint,
    Map<String, EndpointHealth> current,
    DateTime now,
  ) async {
    final health = current[endpoint.id];
    if (health != null) {
      health.state = EndpointState.checking;
    }
    try {
      final result = await _probe(endpoint).timeout(_timeout);
      if (result.verdict == ProbeVerdict.transportFault &&
          result.latencyMillis == null) {
        _logger.debug('probe ${endpoint.id} failed: ${result.reason}');
      }
      return result;
    } on TimeoutException {
      _logger.debug('probe ${endpoint.id} timed out');
      return const ProbeResult.fault('probe timeout');
    }
  }
}
