import '../config/constants/remote_config_keys.dart';
import '../network/api_endpoint.dart';
import '../network/transport_policy.dart';
import '../utils/json_read.dart';

/// One entry of `panels.json`'s `endpoints` array.
class PanelEndpointConfig {
  const PanelEndpointConfig({
    required this.id,
    required this.baseUrl,
    required this.priority,
    required this.enabled,
  });

  final String id;
  final String baseUrl;
  final int priority;
  final bool enabled;

  static PanelEndpointConfig? tryParse(Object? raw) {
    final map = JsonRead.asMap(raw);
    if (map == null) {
      return null;
    }
    final id = JsonRead.textOrNull(map[RemoteConfigKeys.endpointId]);
    final baseUrl = JsonRead.textOrNull(map[RemoteConfigKeys.endpointBaseUrl]);
    if (id == null || id.isEmpty || baseUrl == null || baseUrl.isEmpty) {
      return null;
    }
    return PanelEndpointConfig(
      id: id,
      baseUrl: baseUrl,
      priority: JsonRead.integer(
        map[RemoteConfigKeys.endpointPriority],
        fallback: 1,
      ),
      enabled: JsonRead.boolean(map[RemoteConfigKeys.enabled], fallback: true),
    );
  }
}

/// Health-check tuning published in `panels.json`.
///
/// Absent values fall back to safe defaults. Out-of-range values are clamped
/// rather than trusted: a published `failure_threshold: 0` would open every
/// node on its first hiccup, and a negative interval would be nonsense.
class PanelHealthConfig {
  const PanelHealthConfig({
    this.enabled = true,
    this.intervalSeconds = 300,
    this.timeoutMs = 5000,
    this.failureThreshold = 3,
    this.recoveryThreshold = 2,
  });

  factory PanelHealthConfig.fromJson(Object? raw) {
    final map = JsonRead.asMap(raw);
    if (map == null) {
      return const PanelHealthConfig();
    }
    return PanelHealthConfig(
      enabled: JsonRead.boolean(map[RemoteConfigKeys.enabled], fallback: true),
      intervalSeconds: JsonRead.integer(
        map[RemoteConfigKeys.intervalSeconds],
        fallback: 300,
      ),
      timeoutMs: JsonRead.integer(
        map[RemoteConfigKeys.timeoutMs],
        fallback: 5000,
      ),
      failureThreshold: JsonRead.integer(
        map[RemoteConfigKeys.failureThreshold],
        fallback: 3,
      ),
      recoveryThreshold: JsonRead.integer(
        map[RemoteConfigKeys.recoveryThreshold],
        fallback: 2,
      ),
    );
  }

  final bool enabled;
  final int intervalSeconds;
  final int timeoutMs;
  final int failureThreshold;
  final int recoveryThreshold;

  /// Failure threshold actually used, clamped to at least one failure.
  int get effectiveFailureThreshold =>
      failureThreshold < 1 ? 1 : failureThreshold;

  /// Recovery threshold actually used, clamped to at least one success.
  int get effectiveRecoveryThreshold =>
      recoveryThreshold < 1 ? 1 : recoveryThreshold;

  /// Probe timeout actually used, clamped so it is never zero or negative.
  Duration get timeout =>
      Duration(milliseconds: timeoutMs < 1 ? 5000 : timeoutMs);

  Duration get interval => Duration(seconds: intervalSeconds);
}

/// Parsed `panels.json`.
///
/// Only endpoints that are enabled, belong to [clusterId] and carry a valid
/// http(s) origin survive into [endpoints]; the rest are recorded in
/// [rejected] so a mis-published document is diagnosable rather than silently
/// half-applied.
class PanelsConfig {
  const PanelsConfig._({
    required this.clusterId,
    required this.panelType,
    required this.health,
    required this.endpoints,
    required this.rejected,
  });

  final String? clusterId;
  final String? panelType;
  final PanelHealthConfig health;

  /// Converted endpoints that passed every check.
  final List<ApiEndpoint> endpoints;

  /// Rejected `id`s with the reason, for diagnostics.
  final Map<String, String> rejected;

  bool get isUsable => endpoints.isNotEmpty;

  /// Parses [json], or returns `null` when the document is not usable at all.
  ///
  /// [transportPolicy] decides which addresses are acceptable; an `http://`
  /// endpoint is rejected under the production policy, so a mis-published
  /// document cannot route the token over cleartext.
  static PanelsConfig? tryFromJson(
    Object? json, {
    TransportPolicy transportPolicy = const TransportPolicy(),
  }) {
    final map = JsonRead.asMap(json);
    if (map == null) {
      return null;
    }
    final clusterId = JsonRead.textOrNull(map[RemoteConfigKeys.clusterId]);
    final panelType = JsonRead.textOrNull(map[RemoteConfigKeys.panelType]);
    final health = PanelHealthConfig.fromJson(
      map[RemoteConfigKeys.healthCheck],
    );

    final rejected = <String, String>{};
    final endpoints = <ApiEndpoint>[];
    final seenIds = <String>{};

    final rawEndpoints = map[RemoteConfigKeys.endpoints];
    if (rawEndpoints is! List) {
      return null;
    }
    for (final raw in rawEndpoints) {
      final entry = PanelEndpointConfig.tryParse(raw);
      if (entry == null) {
        rejected['<malformed>'] = 'missing id or base_url';
        continue;
      }
      if (!entry.enabled) {
        rejected[entry.id] = 'disabled';
        continue;
      }
      if (!seenIds.add(entry.id)) {
        rejected[entry.id] = 'duplicate id';
        continue;
      }
      final endpoint = ApiEndpoint(
        id: entry.id,
        clusterId: clusterId ?? '',
        baseUrl: entry.baseUrl,
        priority: entry.priority,
        panelType: panelType ?? '',
      );
      if (!endpoint.isValid) {
        rejected[entry.id] = 'invalid or non-http(s) base_url';
        continue;
      }
      if (!endpoint.isPermittedBy(transportPolicy)) {
        rejected[entry.id] = 'cleartext http is not permitted';
        continue;
      }
      endpoints.add(endpoint);
    }

    return PanelsConfig._(
      clusterId: clusterId,
      panelType: panelType,
      health: health,
      endpoints: endpoints,
      rejected: rejected,
    );
  }

  /// Endpoints sorted by priority then id, as the selector expects to receive.
  List<ApiEndpoint> sortedEndpoints() {
    final copy = List<ApiEndpoint>.of(endpoints)
      ..sort((a, b) {
        final byPriority = a.priority.compareTo(b.priority);
        return byPriority != 0 ? byPriority : a.id.compareTo(b.id);
      });
    return copy;
  }
}
