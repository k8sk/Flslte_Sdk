import 'package:dio/dio.dart';

import '../utils/proxy_endpoint.dart';

/// Host-supplied proxy integration.
///
/// The SDK never depends on a concrete SOCKS/HTTP client. FlClash injects its
/// own implementation here, which keeps this package free of a proxy runtime.
abstract interface class ProxyAdapter {
  /// Installs [endpoint] onto [dio]'s HTTP client adapter.
  void attach(Dio dio, ProxyEndpoint endpoint);
}

/// Leaves [Dio] untouched so that the platform default applies.
class NoopProxyAdapter implements ProxyAdapter {
  const NoopProxyAdapter();

  @override
  void attach(Dio dio, ProxyEndpoint endpoint) {}
}
