import 'package:dio/dio.dart';

import '../auth/auth_failure_policy.dart';
import '../auth/token_manager.dart';
import '../config/constants/http_constants.dart';
import '../config/error_messages.dart';
import '../error/error_message_reader.dart';
import '../error/exception_mapper.dart';
import '../error/flslte_exception.dart';
import '../logging/sdk_logger.dart';
import '../response/api_envelope.dart';
import '../response/envelope_parser.dart';
import 'dio_factory.dart';
import 'http_request.dart';

/// Single exit point for every network call.
///
/// Responsibilities are limited to: issue the request, decode the body through
/// the panel [EnvelopeParser], convert failures into [FlslteException], and —
/// when the host opted into [AuthFailurePolicy.clearToken] — revoke the stored
/// token after a `401`/`403`. Business rules stay in the panel API
/// implementations.
class HttpClient {
  HttpClient({
    required DioTransport transport,
    required String baseUrl,
    required EnvelopeParser parser,
    required SdkErrorMessages messages,
    required SdkLogger logger,
    required TokenManager tokenManager,
    this.authFailurePolicy = AuthFailurePolicy.keepToken,
    this.language,
  }) : _dio = transport.dio,
       _options = transport.requestOptions,
       _ownsDio = transport.ownsDio,
       _baseUrl = baseUrl,
       _parser = parser,
       _messages = messages,
       _logger = logger,
       _tokenManager = tokenManager,
       _mapper = ExceptionMapper(messages);

  final Dio _dio;
  final Options _options;
  final bool _ownsDio;
  final String _baseUrl;
  final EnvelopeParser _parser;
  final SdkErrorMessages _messages;
  final SdkLogger _logger;
  final TokenManager _tokenManager;
  final ExceptionMapper _mapper;

  /// What happens to the stored token after an auth rejection.
  final AuthFailurePolicy authFailurePolicy;

  /// Sent as `Content-Language` so panel messages match the host locale.
  final String? language;

  /// Sends [request] and returns the decoded envelope.
  ///
  /// Throws [ApiException] when the panel reports a business failure, and the
  /// matching transport exception otherwise.
  Future<ApiEnvelope<Object?>> send(HttpRequest request) async {
    final body = await _sendRaw(request);
    final envelope = _parser.parse(body);
    if (envelope.isSuccess) {
      return envelope;
    }
    throw ApiException(
      envelope.message ?? _messages.requestFailed,
      statusCode: envelope.errorCode,
    );
  }

  /// Sends [request] and returns the raw decoded body.
  ///
  /// Used by the few endpoints that answer outside the envelope contract, such
  /// as the checkout instruction payload.
  Future<Object?> sendRaw(HttpRequest request) => _sendRaw(request);

  Future<Object?> _sendRaw(HttpRequest request) async {
    try {
      final response = await _dio.request<dynamic>(
        _absolute(request.path),
        data: request.body,
        queryParameters: request.query,
        options: _mergedOptions(request.method),
      );
      return response.data;
    } on DioException catch (error) {
      final mapped = _translate(error);
      await _enforceAuthPolicy(mapped);
      throw mapped;
    }
  }

  /// Applies [authFailurePolicy] on the unified error exit: a rejected token
  /// clears the stored session before the exception reaches the caller, so
  /// `authStateStream` already reports unauthenticated.
  Future<void> _enforceAuthPolicy(FlslteException error) async {
    if (error is! AuthException) {
      return;
    }
    if (authFailurePolicy != AuthFailurePolicy.clearToken) {
      return;
    }
    try {
      await _tokenManager.clear();
      _logger.info('auth failure policy cleared the stored token');
    } catch (e, stackTrace) {
      _logger.error(
        'failed to clear the token after an auth failure',
        e,
        stackTrace,
      );
    }
  }

  /// The SDK owns the URL it addresses, so the path is resolved here instead of
  /// relying on the transport's `baseUrl`, which may belong to the host.
  String _absolute(String path) {
    if (path.startsWith(HttpConstants.schemeHttp) ||
        path.startsWith(HttpConstants.schemeHttps)) {
      return path;
    }
    final normalized = path.startsWith('/') ? path : '/$path';
    return '$_baseUrl$normalized';
  }

  Options _mergedOptions(String method) {
    final locale = language;
    if (locale == null || locale.isEmpty) {
      return _options.copyWith(method: method);
    }
    return _options.copyWith(
      method: method,
      headers: <String, dynamic>{
        ...?_options.headers,
        HttpConstants.headerLanguage: locale,
      },
    );
  }

  FlslteException _translate(DioException error) {
    final body = error.response?.data;
    final serverMessage = body == null
        ? null
        : _parser.extractErrorMessage(body) ?? ErrorMessageReader.read(body);
    final mapped = _mapper.map(error, serverMessage: serverMessage);
    _logger.debug('request failed: ${mapped.message}');
    return mapped;
  }

  /// Releases the underlying connection pool.
  ///
  /// Does nothing when the transport belongs to the host.
  void close() {
    if (!_ownsDio) {
      _logger.debug('host Dio left open on close');
      return;
    }
    _dio.close(force: true);
  }
}
