/// Lifecycle state of one endpoint.
///
/// `unknown → checking → healthy / degraded / unhealthy → open → halfOpen →
/// healthy`. A node is only ever consulted while it is [healthy]; the failure
/// table in `docs/phase0/RETRY_SAFETY.md` decides which outcomes move it.
enum EndpointState {
  /// Never probed, or the last probe produced no verdict.
  unknown,

  /// A probe is in flight.
  checking,

  /// Serving normally.
  healthy,

  /// Answering, but with errors or high latency; still usable last.
  degraded,

  /// Failing; kept tracked but not consulted.
  unhealthy,

  /// Taken out of rotation by the circuit breaker.
  open,

  /// The cooldown elapsed and one trial probe is allowed.
  halfOpen;

  /// Whether the selector may route a request here.
  bool get isUsable => this == healthy || this == degraded;

  /// Whether the selector considers this node at all.
  ///
  /// `unknown` counts, because a freshly configured endpoint has not been
  /// probed yet and must be usable before the first sweep completes.
  bool get isSelectable =>
      this == healthy ||
      this == degraded ||
      this == unknown ||
      this == checking;

  /// Whether a scheduled sweep should probe this node.
  ///
  /// `open` is excluded: it is only probed once its cooldown elapses, which the
  /// checker decides with `readyForTrial`.
  bool get isProbeable =>
      this == unknown ||
      this == checking ||
      this == healthy ||
      this == degraded ||
      this == unhealthy ||
      this == halfOpen;
}
