import 'dart:async';

import '../error/flslte_exception.dart';
import 'api_endpoint.dart';
import 'api_endpoint_resolver.dart';
import 'endpoint_diagnostics.dart';
import 'endpoint_state.dart';

/// Resolver for the single fixed address a host passed as `baseUrl`.
///
/// Keeps the legacy one-address entry point working unchanged: no probing, no
/// failover, and the same endpoint for the life of the SDK. Wrap a host that
/// has several addresses in order to get the failover behaviour.
class FixedEndpointResolver implements ApiEndpointResolver {
  FixedEndpointResolver({required String baseUrl, String panelType = ''})
    : _endpoint = ApiEndpoint(
        id: 'fixed',
        clusterId: 'fixed',
        baseUrl: baseUrl,
        panelType: panelType,
      );

  final ApiEndpoint _endpoint;
  final StreamController<ApiEndpoint> _controller =
      StreamController<ApiEndpoint>.broadcast();

  @override
  ApiEndpoint get current => _endpoint;

  @override
  List<ApiEndpoint> get knownEndpoints => <ApiEndpoint>[_endpoint];

  @override
  Stream<ApiEndpoint> get currentStream => _controller.stream;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> refreshHealth() async {}

  @override
  Future<void> forceFailover() async {}

  @override
  void reportFailure(String endpointId, FlslteException error) {}

  @override
  Future<EndpointDiagnostics> diagnostics() async => EndpointDiagnostics(
    clusterId: _endpoint.clusterId,
    currentId: _endpoint.id,
    generatedAt: DateTime.now(),
    endpoints: <EndpointDiagnostic>[
      EndpointDiagnostic(
        id: _endpoint.id,
        baseUrl: _endpoint.baseUrl,
        priority: _endpoint.priority,
        state: EndpointState.healthy,
        consecutiveFailures: 0,
        consecutiveSuccesses: 0,
      ),
    ],
  );

  @override
  Future<void> dispose() async {
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }
}
