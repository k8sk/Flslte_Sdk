import 'endpoint_origin.dart';
import 'transport_policy.dart';

/// One address a panel cluster answers on.
///
/// [clusterId] is part of the identity, not decoration: a resolver may only
/// hand out endpoints that belong to the cluster it was configured for, so a
/// mis-published `panels.json` cannot redirect a host's token to an unrelated
/// deployment.
class ApiEndpoint {
  ApiEndpoint({
    required this.id,
    required this.clusterId,
    required String baseUrl,
    this.priority = 1,
    this.panelType = '',
  }) : baseUrl = _normalize(baseUrl);

  final String id;
  final String clusterId;

  /// Absolute http(s) base URL without a trailing slash.
  final String baseUrl;

  /// Lower is preferred.
  final int priority;

  /// Panel family, carried through so diagnostics can report it.
  final String panelType;

  /// Strictly parsed origin, or `null` for an unusable address.
  EndpointOrigin? get origin => EndpointOrigin.parse(baseUrl);

  bool get isValid => origin != null;

  /// Whether this endpoint may be used under [policy].
  ///
  /// A production policy drops every `http://` endpoint here, so a
  /// mis-published configuration cannot route the token over cleartext.
  bool isPermittedBy(TransportPolicy policy) {
    final parsed = origin;
    return parsed != null && policy.permits(parsed);
  }

  /// `baseUrl` plus [path], as one absolute URL.
  String resolve(String path) {
    final normalized = path.startsWith('/') ? path : '/$path';
    return '$baseUrl$normalized';
  }

  static String _normalize(String raw) {
    final trimmed = raw.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  @override
  bool operator ==(Object other) =>
      other is ApiEndpoint &&
      other.id == id &&
      other.clusterId == clusterId &&
      other.baseUrl == baseUrl &&
      other.priority == priority &&
      other.panelType == panelType;

  @override
  int get hashCode => Object.hash(id, clusterId, baseUrl, priority, panelType);

  @override
  String toString() => 'ApiEndpoint($id, $baseUrl, priority: $priority)';
}
