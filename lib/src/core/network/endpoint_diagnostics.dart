import 'endpoint_health.dart';
import 'endpoint_state.dart';

/// One endpoint's condition, as reported to the host.
class EndpointDiagnostic {
  const EndpointDiagnostic({
    required this.id,
    required this.baseUrl,
    required this.priority,
    required this.state,
    required this.consecutiveFailures,
    required this.consecutiveSuccesses,
    this.latencyMillis,
    this.lastSuccessAt,
    this.lastFailureAt,
    this.lastProbeAt,
    this.reason,
  });

  factory EndpointDiagnostic.of({
    required String id,
    required String baseUrl,
    required int priority,
    required EndpointHealth health,
  }) => EndpointDiagnostic(
    id: id,
    baseUrl: baseUrl,
    priority: priority,
    state: health.state,
    consecutiveFailures: health.consecutiveFailures,
    consecutiveSuccesses: health.consecutiveSuccesses,
    latencyMillis: health.latencyMillis,
    lastSuccessAt: health.lastSuccessAt,
    lastFailureAt: health.lastFailureAt,
    lastProbeAt: health.lastProbeAt,
    reason: health.lastReason,
  );

  final String id;
  final String baseUrl;
  final int priority;
  final EndpointState state;
  final int consecutiveFailures;
  final int consecutiveSuccesses;
  final int? latencyMillis;
  final DateTime? lastSuccessAt;
  final DateTime? lastFailureAt;
  final DateTime? lastProbeAt;

  /// Why the node last changed state, when known.
  final String? reason;

  bool get isSelectable => state.isSelectable;
}

/// A snapshot of the whole endpoint manager.
///
/// Hosts surface this in a diagnostics screen and attach it to a bug report;
/// it deliberately carries no token or body content, only endpoint state.
class EndpointDiagnostics {
  const EndpointDiagnostics({
    required this.clusterId,
    required this.currentId,
    required this.endpoints,
    required this.generatedAt,
  });

  /// The cluster the resolver serves.
  final String clusterId;

  /// The endpoint requests currently use, or `null` when every node is out.
  final String? currentId;

  final List<EndpointDiagnostic> endpoints;
  final DateTime generatedAt;

  /// True when at least one endpoint can take a request.
  bool get hasUsableEndpoint =>
      endpoints.any((endpoint) => endpoint.isSelectable);
}
