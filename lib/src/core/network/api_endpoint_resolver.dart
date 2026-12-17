import '../error/flslte_exception.dart';
import 'api_endpoint.dart';
import 'endpoint_diagnostics.dart';

/// Supplies the endpoint a panel request should be sent to.
///
/// The SDK depends only on this interface; the host decides whether the list
/// comes from remote configuration, a hard-coded default, or a single fixed
/// address. Implementations must only ever return an endpoint that belongs to
/// the configured cluster and has a valid origin.
abstract interface class ApiEndpointResolver {
  /// Endpoint in use now, or `null` when every node is unavailable.
  ApiEndpoint? get current;

  /// Every endpoint this resolver may ever return.
  ///
  /// The SDK authorises exactly these origins to receive the panel token. A
  /// resolver that can switch to an address missing from this list would send
  /// authenticated requests to an unauthorised host, so implementations must
  /// declare the whole cluster, not only the current node.
  List<ApiEndpoint> get knownEndpoints;

  /// Emits the current endpoint whenever it changes.
  Stream<ApiEndpoint> get currentStream;

  /// Loads configuration and runs a first health sweep.
  Future<void> initialize();

  /// Runs one sweep immediately instead of waiting for the timer.
  Future<void> refreshHealth();

  /// Moves traffic off [current] even if it has not failed yet.
  Future<void> forceFailover();

  /// Snapshot of every endpoint's state.
  Future<EndpointDiagnostics> diagnostics();

  /// Reports a request-level failure for the endpoint that failed.
  void reportFailure(String endpointId, FlslteException error) {}

  /// Stops timers and closes [currentStream].
  Future<void> dispose();
}
