import 'package:dio/dio.dart';

import '../../logging/sdk_logger.dart';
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
  const RequestLogInterceptor(this._logger, {String? origin})
    : _origin = origin;

  final SdkLogger _logger;
  final String? _origin;

  @override
  String? get origin => _origin;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (_belongs(options)) {
      _logger.debug('--> ${options.method} ${_safeUri(options.uri)}');
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (_belongs(response.requestOptions)) {
      _logger.debug(
        '<-- ${response.statusCode} ${_safeUri(response.requestOptions.uri)} '
        '(${_describe(response.data)})',
      );
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (_belongs(err.requestOptions)) {
      _logger.warning(
        '<-- ${err.response?.statusCode ?? 'no-status'} '
        '${_safeUri(err.requestOptions.uri)} (${err.type.name})',
      );
    }
    handler.next(err);
  }

  bool _belongs(RequestOptions options) {
    final origin = _origin;
    if (origin == null) {
      return true;
    }
    return options.uri.toString().startsWith(origin);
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
