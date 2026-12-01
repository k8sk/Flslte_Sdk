import '../config/constants/network_constants.dart';
import 'api_endpoint.dart';
import 'endpoint_health.dart';
import 'endpoint_state.dart';

/// Chooses the endpoint a request should use.
///
/// Ordering is priority first, then health, then latency. A per-request "pick
/// the lowest latency" policy would flip between nodes on every measurement,
/// so the current endpoint is kept (sticky) as long as it stays acceptable.
class EndpointSelector {
  const EndpointSelector();

  /// The best endpoint, or `null` when every node is out.
  ///
  /// [currentId] is the endpoint in use now; it is retained when it is still
  /// selectable and shares the winning priority, unless it has degraded while a
  /// healthy peer exists.
  ApiEndpoint? select({
    required List<ApiEndpoint> endpoints,
    required Map<String, EndpointHealth> health,
    String? currentId,
    Set<String> exclude = const <String>{},
  }) {
    final ranked = _ranked(
      endpoints.where((e) => !exclude.contains(e.id)).toList(growable: false),
      health,
    );
    if (ranked.isEmpty) {
      return null;
    }
    final best = ranked.first;
    if (currentId != null && currentId != best.endpoint.id) {
      final sticky = _findSticky(ranked, health, currentId, best);
      if (sticky != null) {
        return sticky;
      }
    }
    return best.endpoint;
  }

  List<_Candidate> _ranked(
    List<ApiEndpoint> endpoints,
    Map<String, EndpointHealth> health,
  ) {
    final candidates = <_Candidate>[];
    for (final endpoint in endpoints) {
      final state = health[endpoint.id];
      if (state == null) {
        candidates.add(_Candidate(endpoint, 1, null));
        continue;
      }
      if (!state.state.isSelectable) {
        continue;
      }
      candidates.add(_Candidate(endpoint, _rankOf(state), state.latencyMillis));
    }
    candidates.sort(_compare);
    return candidates;
  }

  ApiEndpoint? _findSticky(
    List<_Candidate> ranked,
    Map<String, EndpointHealth> health,
    String currentId,
    _Candidate best,
  ) {
    for (final candidate in ranked) {
      if (candidate.endpoint.id != currentId) {
        continue;
      }
      // Stay put on the highest priority, and keep a degraded node only when no
      // fully healthy peer of the same priority can take over.
      final sameTier = candidate.endpoint.priority == best.endpoint.priority;
      final healthyEnough = _rankOf(health[currentId]) <= 1;
      return sameTier && healthyEnough ? candidate.endpoint : null;
    }
    return null;
  }

  static int _rankOf(EndpointHealth? health) {
    if (health == null) {
      return 1;
    }
    switch (health.state) {
      case EndpointState.healthy:
        return 0;
      case EndpointState.unknown:
      case EndpointState.checking:
        return 1;
      case EndpointState.degraded:
        return 2;
      case EndpointState.unhealthy:
      case EndpointState.open:
      case EndpointState.halfOpen:
        return 3;
    }
  }

  static int _compare(_Candidate a, _Candidate b) {
    final byPriority = a.endpoint.priority.compareTo(b.endpoint.priority);
    if (byPriority != 0) {
      return byPriority;
    }
    final byRank = a.rank.compareTo(b.rank);
    if (byRank != 0) {
      return byRank;
    }
    final byLatency = (a.latency ?? NetworkConstants.unknownLatencyMillis)
        .compareTo(b.latency ?? NetworkConstants.unknownLatencyMillis);
    if (byLatency != 0) {
      return byLatency;
    }
    return a.endpoint.id.compareTo(b.endpoint.id);
  }
}

/// A selectable endpoint with its sort keys already computed.
class _Candidate {
  const _Candidate(this.endpoint, this.rank, this.latency);

  final ApiEndpoint endpoint;
  final int rank;
  final int? latency;
}
