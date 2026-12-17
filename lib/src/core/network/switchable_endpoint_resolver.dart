import 'dart:async';

import '../error/flslte_exception.dart';
import 'api_endpoint.dart';
import 'api_endpoint_resolver.dart';
import 'endpoint_diagnostics.dart';

/// Keeps one resolver identity while configuration changes.
class SwitchableEndpointResolver implements ApiEndpointResolver {
  /// Wraps the initial fallback or cached resolver.
  SwitchableEndpointResolver(ApiEndpointResolver initial)
    : _delegate = initial {
    _watch(initial);
  }

  ApiEndpointResolver _delegate;
  StreamSubscription<ApiEndpoint>? _subscription;
  final StreamController<ApiEndpoint> _changes =
      StreamController<ApiEndpoint>.broadcast();
  bool _disposed = false;

  /// Replaces the active resolver and closes the previous resolver.
  Future<void> replace(ApiEndpointResolver next) async {
    if (_disposed) {
      await next.dispose();
      return;
    }
    final previous = _delegate;
    await _subscription?.cancel();
    _delegate = next;
    _watch(next);
    final current = next.current;
    if (current != null && !_changes.isClosed) {
      _changes.add(current);
    }
    if (!identical(previous, next)) {
      await previous.dispose();
    }
  }

  @override
  ApiEndpoint? get current => _delegate.current;

  @override
  List<ApiEndpoint> get knownEndpoints => _delegate.knownEndpoints;

  @override
  Stream<ApiEndpoint> get currentStream => _changes.stream;

  @override
  Future<void> initialize() => _delegate.initialize();

  @override
  Future<void> refreshHealth() => _delegate.refreshHealth();

  @override
  Future<void> forceFailover() => _delegate.forceFailover();

  @override
  Future<EndpointDiagnostics> diagnostics() => _delegate.diagnostics();

  @override
  void reportFailure(String endpointId, FlslteException error) =>
      _delegate.reportFailure(endpointId, error);

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await _subscription?.cancel();
    await _delegate.dispose();
    await _changes.close();
  }

  void _watch(ApiEndpointResolver resolver) {
    _subscription = resolver.currentStream.listen((endpoint) {
      if (!_changes.isClosed) {
        _changes.add(endpoint);
      }
    });
  }
}
