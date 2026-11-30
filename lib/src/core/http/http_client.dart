import 'package:dio/dio.dart';

import '../auth/auth_failure_policy.dart';
import '../auth/token_manager.dart';
import '../config/constants/http_constants.dart';
import '../config/error_messages.dart';
import '../error/error_message_reader.dart';
import '../error/exception_mapper.dart';
import '../error/flslte_exception.dart';
import '../logging/sdk_logger.dart';
import '../network/api_endpoint.dart';
import '../network/api_endpoint_resolver.dart';
import '../network/retry_policy.dart';
import '../network/transport_classifier.dart';
import '../response/api_envelope.dart';
import '../response/envelope_parser.dart';
import 'dio_factory.dart';
import 'http_request.dart';

/// Reports a request outcome back to the endpoint manager.
///
/// `HttpClient` stays ignorant of which resolver implementation is in use, so
/// a fixed single-address resolver simply leaves this hook unset.
typedef EndpointReporter =
    void Function(String endpointId, FlslteException error);

/// Single exit point for every network call.
///
/// Responsibilities are limited to: resolve the endpoint for each request,
/// issue it, decode the body through the panel [EnvelopeParser], retry only
/// what is safe to retry, report failures to the endpoint manager, and convert
/// failures into [FlslteException]. Business rules stay in the panel API
/// implementations.
class HttpClient {
  HttpClient({
    required DioTransport transport,
    required ApiEndpointResolver resolver,
    required EnvelopeParser parser,
    required SdkErrorMessages messages,
    required SdkLogger logger,
    required TokenManager tokenManager,
    this.authFailurePolicy = AuthFailurePolicy.keepToken,
    this.language,
    this.retryPolicy = const RetryPolicy(),
    this.reporter,
  }) : _dio = transport.dio,
       _options = transport.requestOptions,
       _ownsDio = transport.ownsDio,
       _resolver = resolver,
       _parser = parser,
       _messages = messages,
       _logger = logger,
       _tokenManager = tokenManager,
       _mapper = ExceptionMapper(messages);

  final Dio _dio;
  final Options _options;
  final bool _ownsDio;
  final ApiEndpointResolver _resolver;
  final EnvelopeParser _parser;
  final SdkErrorMessages _messages;
  final SdkLogger _logger;
  final TokenManager _tokenManager;
  final ExceptionMapper _mapper;

  /// What happens to the stored token after an auth rejection.
  final AuthFailurePolicy authFailurePolicy;

  /// Sent as `Content-Language` so panel messages match the host locale.
  final String? language;

  final RetryPolicy retryPolicy;
  final EndpointReporter? reporter;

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
    final safety = request.retrySafety;
    // The endpoint that produced the final failure. Reported once, after the
    // retries settle, so one user action cannot count as several failures and
    // trip the circuit breaker early.
    String? failedEndpointId;
    FlslteException? lastError;
    try {
      return await retryPolicy.run(
        (_) => _attemptOnce(
          request,
          onFailure: (id, error) {
            failedEndpointId = id;
            lastError = error;
          },
        ),
        safety: safety,
        isRetryable: (error) =>
            error is FlslteException &&
            TransportClassifier.isEndpointFault(error),
      );
    } finally {
      final endpointId = failedEndpointId;
      final error = lastError;
      if (endpointId != null && error != null) {
        reporter?.call(endpointId, error);
      }
    }
  }

  Future<Object?> _attemptOnce(
    HttpRequest request, {
    required void Function(String endpointId, FlslteException error) onFailure,
  }) async {
    final endpoint = _resolver.current;
    if (endpoint == null) {
      throw NetworkException(_messages.networkUnreachable);
    }
    try {
      final response = await _dio.request<dynamic>(
        _absolute(endpoint, request.path),
        data: request.body,
        queryParameters: request.query,
        options: _mergedOptions(request.method),
      );
      return response.data;
    } on DioException catch (error) {
      final mapped = _translate(error);
      await _enforceAuthPolicy(mapped);
      onFailure(endpoint.id, mapped);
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

  /// Resolves [path] against the current endpoint.
  ///
  /// The SDK owns the URL it addresses, so it is built here instead of relying
  /// on the transport's `baseUrl`, which may belong to the host and may point
  /// at whichever node the resolver is using right now.
  String _absolute(ApiEndpoint endpoint, String path) {
    if (path.startsWith(HttpConstants.schemeHttp) ||
        path.startsWith(HttpConstants.schemeHttps)) {
      return path;
    }
    return endpoint.resolve(path);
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
