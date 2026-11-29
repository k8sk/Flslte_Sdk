import 'dart:convert';

import 'package:dio/dio.dart';

import '../../config/http_config.dart';
import '../../logging/sdk_logger.dart';
import 'sdk_interceptor.dart';

/// Removes a deployment-specific marker from response bodies and decodes JSON.
///
/// Decoding is best effort: a body that is not JSON passes through untouched
/// so the envelope parser can surface a meaningful error.
///
/// With [origin] set the interceptor ignores responses outside the panel origin:
/// a host-owned Dio also carries the host's own traffic, whose bodies must not
/// be rewritten by the SDK.
class BodyInterceptor extends Interceptor with SdkInterceptor {
  const BodyInterceptor({
    required this.httpConfig,
    required this.logger,
    this.origin,
  });

  final HttpConfig httpConfig;
  final SdkLogger logger;

  @override
  final String? origin;

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (_belongs(response.requestOptions)) {
      response.data = decode(response.data);
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final response = err.response;
    if (response != null && _belongs(response.requestOptions)) {
      response.data = decode(response.data);
    }
    handler.next(err);
  }

  bool _belongs(RequestOptions options) {
    final origin = this.origin;
    if (origin == null) {
      return true;
    }
    return options.uri.toString().startsWith(origin);
  }

  /// Decodes [body] for transport-level consumption.
  Object? decode(Object? body) {
    if (body is! String) {
      return body;
    }
    final stripped = _stripMarker(body).trim();
    if (stripped.isEmpty) {
      return null;
    }
    if (!_looksLikeJson(stripped)) {
      return stripped;
    }
    try {
      return jsonDecode(stripped);
    } on FormatException catch (error) {
      logger.warning('response body is not valid json', error);
      return stripped;
    }
  }

  String _stripMarker(String body) {
    final marker = httpConfig.obfuscationPrefix;
    if (!httpConfig.usesDeobfuscation || marker == null || marker.isEmpty) {
      return body;
    }
    return body.replaceAll(marker, '');
  }

  bool _looksLikeJson(String body) =>
      body.startsWith('{') || body.startsWith('[') || body.startsWith('"');
}
