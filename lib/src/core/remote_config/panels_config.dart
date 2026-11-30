import '../network/api_endpoint.dart';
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
    final id = JsonRead.textOrNull(map['id']);
    final baseUrl = JsonRead.textOrNull(map['base_url']);
    if (id == null || id.isEmpty || baseUrl == null || baseUrl.isEmpty) {
      return null;
    }
    return PanelEndpointConfig(
      id: id,
      baseUrl: baseUrl,
      priority: JsonRead.integer(map['priority'], fallback: 1),
      enabled: JsonRead.boolean(map['enabled'], fallback: true),
    );
  }
}

/// Health-check tuning published in `panels.json`.
///
/// Absent values fall back to [NetworkConstants] defaults, so a minimal
/// document still produces a safe configuration.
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
      enabled: JsonRead.boolean(map['enabled'], fallback: true),
      intervalSeconds: JsonRead.integer(map['interval_seconds'], fallback: 300),
      timeoutMs: JsonRead.integer(map['timeout_ms'], fallback: 5000),
      failureThreshold: JsonRead.integer(map['failure_threshold'], fallback: 3),
      recoveryThreshold: JsonRead.integer(
        map['recovery_threshold'],
        fallback: 2,
      ),
    );
  }

  final bool enabled;
  final int intervalSeconds;
  final int timeoutMs;
  final int failureThreshold;
  final int recoveryThreshold;

  Duration get interval => Duration(seconds: intervalSeconds);
  Duration get timeout => Duration(milliseconds: timeoutMs);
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
  static PanelsConfig? tryFromJson(Object? json) {
    final map = JsonRead.asMap(json);
    if (map == null) {
      return null;
    }
    final clusterId = JsonRead.textOrNull(map['cluster_id']);
    final panelType = JsonRead.textOrNull(map['panel_type']);
    final health = PanelHealthConfig.fromJson(map['health_check']);

    final rejected = <String, String>{};
    final endpoints = <ApiEndpoint>[];
    final seenIds = <String>{};

    final rawEndpoints = map['endpoints'];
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
