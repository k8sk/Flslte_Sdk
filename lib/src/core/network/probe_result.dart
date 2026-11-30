import 'api_endpoint.dart';
import 'probe_verdict.dart';

/// Outcome of one health probe.
class ProbeResult {
  const ProbeResult({required this.verdict, this.latencyMillis, this.reason});

  /// The node answered successfully.
  const ProbeResult.healthy(this.latencyMillis)
    : verdict = ProbeVerdict.healthy,
      reason = null;

  /// A transport fault or an unusable answer.
  const ProbeResult.fault([this.reason = 'transport failure'])
    : verdict = ProbeVerdict.transportFault,
      latencyMillis = null;

  /// TLS rejection; the node is isolated and the certificate stays enforced.
  const ProbeResult.certificateRejected()
    : verdict = ProbeVerdict.certificateError,
      latencyMillis = null,
      reason = 'certificate rejected';

  final ProbeVerdict verdict;
  final int? latencyMillis;
  final String? reason;

  bool get isHealthy => verdict == ProbeVerdict.healthy;

  /// Same verdict with [latencyMillis] filled in when the probe did not time
  /// itself.
  ProbeResult withLatency(int measured) => ProbeResult(
    verdict: verdict,
    latencyMillis: latencyMillis ?? measured,
    reason: reason,
  );

  @override
  String toString() =>
      'ProbeResult(${verdict.name}, ${latencyMillis ?? '-'}ms'
      '${reason == null ? '' : ', $reason'})';
}

/// Performs one health probe against [endpoint].
///
/// Supplied by the host (a real HTTP call to a read-only path) or by a test.
typedef HealthProbe = Future<ProbeResult> Function(ApiEndpoint endpoint);
