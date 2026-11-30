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
  });

  EndpointState state;
  int consecutiveFailures;
  int consecutiveSuccesses;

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
        // A gateway fault still counts against the node; it must not be
        // recorded through the success path or the counter resets.
        _fail(now, 'server error');
        if (state != EndpointState.open) {
          state = EndpointState.degraded;
        }
      case ProbeVerdict.neutral:
        // The node answered coherently but said nothing about its health (for
        // example the probe path requires auth). Leave a settled state alone,
        // but never strand an endpoint in `checking`: that would rank it below
        // a healthy peer forever.
        if (state == EndpointState.checking || state == EndpointState.unknown) {
          state = EndpointState.healthy;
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

  /// Takes the node out of rotation immediately, ignoring the threshold.
  ///
  /// Used by `forceFailover` and by failures the operator must not wait on.
  void forceOpen(String reason, DateTime now) {
    state = EndpointState.open;
    openedAt = now;
    lastFailureAt = now;
    lastReason = reason;
    consecutiveSuccesses = 0;
  }

  /// Whether the cooldown elapsed and a trial is now allowed.
  bool readyForTrial(DateTime now) {
    final opened = openedAt;
    return state == EndpointState.open &&
        opened != null &&
        now.difference(opened) >= NetworkConstants.openCooldown;
  }

  void _succeed(DateTime now, int? latency) {
    lastSuccessAt = now;
    consecutiveFailures = 0;
    consecutiveSuccesses++;
    if (latency != null) {
      latencyMillis = _ewma(latencyMillis, latency);
    }
    // A node that was taken out of rotation has to prove itself over the whole
    // recovery window; a node that only wobbled returns on the first good probe.
    final needsStability =
        state == EndpointState.open ||
        state == EndpointState.halfOpen ||
        state == EndpointState.unhealthy;
    if (!needsStability ||
        consecutiveSuccesses >= NetworkConstants.recoveryThreshold) {
      state = EndpointState.healthy;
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
        consecutiveFailures >= NetworkConstants.failureThreshold) {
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
