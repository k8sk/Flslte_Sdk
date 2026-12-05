/// Tuning for the endpoint manager: probe cadence, circuit breaker
/// thresholds and selection behaviour.
///
/// The values mirror the defaults in `panels.json`; a deployment overrides them
/// from remote configuration without touching this class.
abstract final class NetworkConstants {
  /// Upper bound on one health probe.
  static const Duration probeTimeout = Duration(seconds: 5);

  /// Delay between scheduled health sweeps.
  static const Duration probeInterval = Duration(seconds: 300);

  /// Floor for a published probe interval, so a bad config cannot cause a
  /// probe storm.
  static const Duration minimumProbeInterval = Duration(seconds: 30);

  /// Consecutive endpoint-attributable failures that open a node.
  static const int failureThreshold = 3;

  /// Consecutive probe successes that trust an open node again.
  static const int recoveryThreshold = 2;

  /// Time an opened node stays out of rotation before it may be probed.
  static const Duration openCooldown = Duration(seconds: 60);

  /// Weight of the newest sample in the latency average.
  static const double ewmaAlpha = 0.3;

  /// Probes in flight at once during one sweep.
  static const int maxConcurrentProbes = 4;

  /// Score given to a node that has never reported a latency, so a measured
  /// healthy peer wins the tie instead of an untested one.
  static const int unknownLatencyMillis = 1 << 30;
}
