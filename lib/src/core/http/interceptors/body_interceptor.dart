import 'dart:convert';

import 'package:dio/dio.dart';

import '../../config/http_config.dart';
import '../../logging/sdk_logger.dart';
import '../../network/endpoint_origin.dart';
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
    this.origins,
    this.originsProvider,
  });

  final HttpConfig httpConfig;
  final SdkLogger logger;

  @override
  final Set<EndpointOrigin>? origins;

  @override
  final Set<EndpointOrigin>? Function()? originsProvider;

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (belongs(response.requestOptions)) {
      response.data = decode(response.data);
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final response = err.response;
    if (response != null && belongs(response.requestOptions)) {
      response.data = decode(response.data);
    }
    handler.next(err);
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
    // The marker is a prefix a reverse proxy prepends; a payload that happens
    // to contain the same text further in must reach the parser unchanged.
    final trimmed = body.trimLeft();
    if (!trimmed.startsWith(marker)) {
      return body;
    }
    return trimmed.substring(marker.length);
  }

  bool _looksLikeJson(String body) =>
      body.startsWith('{') || body.startsWith('[') || body.startsWith('"');
}
