import '../config/constants/http_constants.dart';
import '../error/flslte_exception.dart';
import 'probe_verdict.dart';

/// Classifies a request-level failure for endpoint health and retry.
///
/// Deliberately narrower than [ProbePolicy], which scores any 5xx as degraded.
/// A health probe is a read, so a 500 there means the node is unwell. A real
/// request is different: both panels report **business** failures through HTTP
/// 500 (V2Board uses it for every error), so counting those against a node
/// would take a healthy endpoint out of rotation over a bad coupon code. Only
/// the gateway-style statuses the spec names — 502/503/504 — blame the node.
abstract final class TransportClassifier {
  /// Health verdict for a failed request on an endpoint.
  static ProbeVerdict classify(FlslteException error) {
    if (error is TransportPolicyException) {
      // The SDK refused to send; nothing reached the node, so this says
      // nothing about its health. Counting it would let a misconfiguration
      // open a node that is actually fine.
      return ProbeVerdict.neutral;
    }
    if (error is CertificateException) {
      return ProbeVerdict.certificateError;
    }
    if (error is NetworkException || error is RequestTimeoutException) {
      return ProbeVerdict.transportFault;
    }
    if (error is RequestCancelledException) {
      return ProbeVerdict.neutral;
    }
    final status = error.statusCode;
    if (status != null && _isGatewayFault(status)) {
      return ProbeVerdict.degraded;
    }
    // 401/403/400/422/429, a plain 500 and any business failure leave health
    // alone: another endpoint would answer the same way.
    return ProbeVerdict.neutral;
  }

  /// Whether retrying [error] on another endpoint could help.
  ///
  /// A transport fault or a gateway status is worth one cross-endpoint attempt;
  /// a certificate error, a 4xx, a business 500 or a cancellation is not.
  static bool isEndpointFault(FlslteException error) {
    final verdict = classify(error);
    return verdict == ProbeVerdict.transportFault ||
        verdict == ProbeVerdict.degraded;
  }

  static bool _isGatewayFault(int status) =>
      status == HttpConstants.statusBadGateway ||
      status == HttpConstants.statusServiceUnavailable ||
      status == HttpConstants.statusGatewayTimeout;
}
