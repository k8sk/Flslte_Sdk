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
    int failureThreshold = NetworkConstants.failureThreshold,
    int recoveryThreshold = NetworkConstants.recoveryThreshold,
  }) : _probe = probe,
       _logger = logger,
       _timeout = timeout,
       _maxConcurrent = maxConcurrent,
       _failureThreshold = failureThreshold,
       _recoveryThreshold = recoveryThreshold;

  final HealthProbe _probe;
  final SdkLogger _logger;
  final Duration _timeout;
  final int _maxConcurrent;
  final int _failureThreshold;
  final int _recoveryThreshold;

  /// A health record carrying this checker's thresholds.
  EndpointHealth newHealth() => EndpointHealth(
    failureThreshold: _failureThreshold,
    recoveryThreshold: _recoveryThreshold,
  );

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
    // Remember which nodes were open when the sweep began. The state is used to
    // decide the transition, so it must be captured before any probe runs: a
    // probe marks its node `checking`, and reading it afterwards would miss the
    // `open` state entirely and skip the half-open trial.
    final wasOpen = <String>{};
    final targets = <ApiEndpoint>[];
    for (final endpoint in endpoints) {
      final health = current[endpoint.id];
      if (health == null) {
        current[endpoint.id] = newHealth();
        targets.add(endpoint);
        continue;
      }
      if (health.state == EndpointState.open) {
        wasOpen.add(endpoint.id);
        if (!health.readyForTrial(now)) {
          continue;
        }
      } else if (!health.state.isProbeable) {
        continue;
      }
      targets.add(endpoint);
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
      final endpoint = targets[i];
      final health = current[endpoint.id]!;
      if (result == null) {
        // Cancelled or disposed mid-sweep: restore the state we captured so a
        // skipped probe never leaves the node stuck in `checking`.
        _restore(health, wasOpen.contains(endpoint.id));
        continue;
      }
      // The probe marks its node `checking`. Put the state back to the one the
      // transition must be judged against, or a half-open trial would be read
      // as a fresh node and skip the recovery threshold.
      if (wasOpen.contains(endpoint.id)) {
        health.state = EndpointState.halfOpen;
      } else {
        health.state = _stateBeforeProbe[health] ?? EndpointState.checking;
      }
      health.observe(result.verdict, now, latency: result.latencyMillis);
      _logger.debug(
        'probe ${endpoint.id}: ${result.verdict.name} '
        '-> ${health.state.name}',
      );
    }
    _stateBeforeProbe.clear();
    return current;
  }

  /// Returns a node to the state it had before the sweep started.
  void _restore(EndpointHealth health, bool wasOpen) {
    health.state = wasOpen ? EndpointState.open : EndpointState.unhealthy;
  }

  /// State each node held before its probe set it to `checking`.
  final Map<EndpointHealth, EndpointState> _stateBeforeProbe =
      <EndpointHealth, EndpointState>{};

  Future<ProbeResult?> _probeOne(
    ApiEndpoint endpoint,
    Map<String, EndpointHealth> current,
    DateTime now,
  ) async {
    final health = current[endpoint.id];
    if (health != null) {
      _stateBeforeProbe[health] = health.state;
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
    } on Object catch (error) {
      // A probe is host-supplied code; if it throws something other than a
      // timeout, the node is unreachable in exactly the same way. Letting the
      // exception escape would abort the whole sweep and leave this node stuck
      // in `checking`.
      _logger.debug('probe ${endpoint.id} threw: $error');
      return const ProbeResult.fault('probe error');
    }
  }
}
