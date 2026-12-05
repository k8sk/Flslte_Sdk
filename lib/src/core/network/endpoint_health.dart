import '../config/constants/network_constants.dart';
import 'endpoint_state.dart';
import 'probe_verdict.dart';

/// Mutable health record for one endpoint.
///
/// Owned by the resolver and mutated only under its lock, so the counters a
/// selection reads are always a consistent snapshot.
class EndpointHealth {
  EndpointHealth({
    this.state = EndpointState.unknown,
    this.consecutiveFailures = 0,
    this.consecutiveSuccesses = 0,
    this.latencyMillis,
    this.failureThreshold = NetworkConstants.failureThreshold,
    this.recoveryThreshold = NetworkConstants.recoveryThreshold,
  });

  EndpointState state;
  int consecutiveFailures;
  int consecutiveSuccesses;

  /// Consecutive endpoint-attributable failures that open this node.
  final int failureThreshold;

  /// Consecutive probe successes an opened node needs before it rejoins.
  final int recoveryThreshold;

  /// EWMA of successful probe latency, or `null` before the first success.
  int? latencyMillis;

  DateTime? lastSuccessAt;
  DateTime? lastFailureAt;
  DateTime? lastProbeAt;
  DateTime? openedAt;

  /// The reason most recently recorded against this node.
  String? lastReason;

  /// Applies a probe result at [now] with the given round-trip latency.
  void observe(ProbeVerdict verdict, DateTime now, {int? latency}) {
    lastProbeAt = now;
    switch (verdict) {
      case ProbeVerdict.healthy:
        _succeed(now, latency);
      case ProbeVerdict.degraded:
        // A gateway fault is still a failure, even once. A half-open trial
        // that fails must reopen immediately rather than advance recovery.
        _fail(now, 'server error');
        if (state != EndpointState.open) {
          state = EndpointState.degraded;
        }
      case ProbeVerdict.neutral:
        // The node answered coherently but said nothing about its health (for
        // example the probe path requires auth). Only a node that was merely
        // `checking` has no verdict yet, and leaving it there would rank it
        // below a healthy peer forever; every other state is decided.
        if (state == EndpointState.checking) {
          state = EndpointState.unknown;
        }
      case ProbeVerdict.transportFault:
        _fail(now, 'transport failure');
      case ProbeVerdict.certificateError:
        state = EndpointState.unhealthy;
        openedAt = null;
        lastFailureAt = now;
        consecutiveSuccesses = 0;
        lastReason = 'certificate rejected';
    }
  }

  /// Records a failure not caused by a probe, such as a request that failed.
  void recordFailure(String reason, DateTime now) => _fail(now, reason);

  /// Whether the cooldown elapsed and a trial is now allowed.
  bool readyForTrial(DateTime now) {
    final opened = openedAt;
    return state == EndpointState.open &&
        opened != null &&
        now.difference(opened) >= NetworkConstants.openCooldown;
  }

  void _succeed(DateTime now, int? latency) {
    lastSuccessAt = now;
    consecutiveSuccesses++;
    if (latency != null) {
      latencyMillis = _ewma(latencyMillis, latency);
    }
    // A node taken out of rotation has to prove itself over the whole recovery
    // window; a node that only wobbled returns on the first good probe.
    final needsStability =
        state == EndpointState.open ||
        state == EndpointState.halfOpen ||
        state == EndpointState.unhealthy;
    if (!needsStability || consecutiveSuccesses >= recoveryThreshold) {
      state = EndpointState.healthy;
      consecutiveFailures = 0;
      openedAt = null;
      lastReason = null;
    }
  }

  void _fail(DateTime now, String reason) {
    lastFailureAt = now;
    lastReason = reason;
    consecutiveSuccesses = 0;
    consecutiveFailures++;
    if (state == EndpointState.halfOpen ||
        consecutiveFailures >= failureThreshold) {
      state = EndpointState.open;
      openedAt = now;
      return;
    }
    // Below the threshold the node is still consulted, but marked degraded so
    // the selector prefers a fully healthy peer when their priorities tie.
    state = EndpointState.degraded;
  }

  static int _ewma(int? previous, int sample) {
    if (previous == null) {
      return sample;
    }
    const alpha = NetworkConstants.ewmaAlpha;
    return (alpha * sample + (1 - alpha) * previous).round();
  }
}
