/// How one probe outcome should move an endpoint's health counters.
///
/// Maps the spec's failure table: transport faults count against the node and
/// are safe to retry elsewhere; 5xx marks it degraded; 4xx is the caller's
/// problem and must not move the node; a certificate error quarantines it
/// without ever relaxing TLS.
enum ProbeVerdict {
  /// A successful read.
  healthy,

  /// Reached the node but it answered with a server-side error.
  degraded,

  /// Transport-level fault (DNS, connect, reset, timeout).
  transportFault,

  /// TLS rejection; the node stays isolated and the certificate is not bypassed.
  certificateError,

  /// 401/403/400/422/429 — a node-independent answer that leaves health alone.
  neutral,
}

/// Classification of one HTTP status for health purposes.
abstract final class ProbePolicy {
  /// Verdict for [statusCode], optionally reduced by a transport failure.
  static ProbeVerdict verdictFor(int? statusCode) {
    if (statusCode == null) {
      return ProbeVerdict.transportFault;
    }
    if (statusCode >= 200 && statusCode < 300) {
      return ProbeVerdict.healthy;
    }
    if (statusCode >= 500) {
      return ProbeVerdict.degraded;
    }
    return ProbeVerdict.neutral;
  }
}
