import 'package:dio/dio.dart';

import '../../logging/sdk_logger.dart';
import '../../network/endpoint_origin.dart';
import 'sdk_interceptor.dart';

/// Emits one debug line per request/response pair.
///
/// Bodies are never logged, and query strings are dropped before logging:
/// several panel endpoints carry the subscription token in the query, so the
/// raw URI would leak a credential into host logs.
///
/// With [origin] set the interceptor ignores requests outside the panel origin,
/// so a host-owned Dio does not log the host's own traffic through the SDK.
class RequestLogInterceptor extends Interceptor with SdkInterceptor {
  const RequestLogInterceptor(
    this._logger, {
    this.origins,
    this.originsProvider,
  });

  final SdkLogger _logger;

  @override
  final Set<EndpointOrigin>? origins;

  @override
  final Set<EndpointOrigin>? Function()? originsProvider;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (belongs(options)) {
      _logger.debug('--> ${options.method} ${_safeUri(options.uri)}');
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (belongs(response.requestOptions)) {
      _logger.debug(
        '<-- ${response.statusCode} ${_safeUri(response.requestOptions.uri)} '
        '(${_describe(response.data)})',
      );
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (belongs(err.requestOptions)) {
      _logger.warning(
        '<-- ${err.response?.statusCode ?? 'no-status'} '
        '${_safeUri(err.requestOptions.uri)} (${err.type.name})',
      );
    }
    handler.next(err);
  }

  /// Path only: scheme, host and query are dropped so no credential reaches a
  /// log sink.
  String _safeUri(Uri uri) => uri.path;

  String _describe(Object? body) {
    if (body == null) {
      return 'empty';
    }
    if (body is Map) {
      return 'map(${body.length})';
    }
    if (body is List) {
      return 'list(${body.length})';
    }
    if (body is String) {
      return 'text(${body.length})';
    }
    return body.runtimeType.toString();
  }
}
