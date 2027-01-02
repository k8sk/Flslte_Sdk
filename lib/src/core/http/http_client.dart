import 'dart:async';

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
import '../network/transport_policy.dart';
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
    this.transportPolicy = const TransportPolicy(),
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

  /// Whether cleartext transport is allowed; production forbids it.
  final TransportPolicy transportPolicy;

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
    // Endpoints already tried for this request, so a retry cannot bounce back
    // to a node that just failed.
    final attempted = <String>{};
    return retryPolicy.run(
      (attempt) => _attemptOnce(
        request,
        attempt: attempt,
        attempted: attempted,
        // Report each attempt immediately: the resolver has to update the
        // endpoint's health before the next attempt picks one, which is what
        // makes failover happen inside a single request. Reporting per attempt
        // is safe because a retry deliberately lands on a *different* node.
        onFailure: (id, error) {
          final report = reporter;
          if (report == null) {
            _resolver.reportFailure(id, error);
          } else {
            report(id, error);
          }
        },
      ),
      safety: safety,
      isRetryable: (error) =>
          error is FlslteException &&
          TransportClassifier.isEndpointFault(error),
    );
  }

  Future<Object?> _attemptOnce(
    HttpRequest request, {
    required int attempt,
    required Set<String> attempted,
    required void Function(String endpointId, FlslteException error) onFailure,
  }) async {
    var endpoint = _resolver.current;
    if (endpoint == null) {
      throw NetworkException(_messages.networkUnreachable);
    }
    // A retry should move to a node that has not failed this request yet. The
    // resolver may not have reselected on its own (it can stay sticky), so ask
    // it explicitly to move on before reusing the node we just failed on. A
    // single-endpoint deployment has nothing to move to, so retrying the same
    // node there remains allowed — that is the legacy single-baseUrl mode.
    if (attempt > 1 &&
        attempted.contains(endpoint.id) &&
        _hasUntriedEndpoint(attempted)) {
      await _resolver.forceFailover();
      endpoint = _resolver.current;
      if (endpoint == null) {
        throw NetworkException(_messages.networkUnreachable);
      }
    }
    final uri = _absolute(endpoint, request.path);
    _enforceTransportPolicy(uri);
    attempted.add(endpoint.id);
    try {
      final response = await _dio
          .request<dynamic>(
            uri,
            data: request.body,
            queryParameters: request.query,
            options: _mergedOptions(request.method),
          )
          // Dio's receive timeout measures an idle gap, not wall-clock time,
          // so a slow-drip body would never trip it. Cap each attempt.
          .timeout(retryPolicy.totalBudget);
      return response.data;
    } on TimeoutException catch (error) {
      final mapped = RequestTimeoutException(_messages.requestTimeout);
      _logger.warning('request exceeded its attempt budget', error);
      onFailure(endpoint.id, mapped);
      throw mapped;
    } on DioException catch (error) {
      final mapped = _translate(error);
      await _enforceAuthPolicy(mapped);
      onFailure(endpoint.id, mapped);
      throw mapped;
    } on Object catch (error, stackTrace) {
      // A host interceptor or adapter can throw outside dio; callers still get
      // the unified exception hierarchy instead of a raw error.
      if (error is FlslteException) {
        rethrow;
      }
      final mapped = NetworkException(_messages.networkUnreachable);
      _logger.error('request failed outside dio', error, stackTrace);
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

  /// Per-request options.
  ///
  /// Redirects are never followed automatically: a 3xx could point at another
  /// host, or from https back to http, and Dio would forward the
  /// `Authorization` header along with it. Surfacing the redirect as an error
  /// keeps the token on the origin it was authorised for.
  Options _mergedOptions(String method) {
    final base = _options.copyWith(
      method: method,
      followRedirects: false,
      receiveDataWhenStatusError: true,
    );
    final locale = language;
    if (locale == null || locale.isEmpty) {
      return base;
    }
    return base.copyWith(
      headers: <String, dynamic>{
        ...?base.headers,
        HttpConstants.headerLanguage: locale,
      },
    );
  }

  /// Whether any endpoint the resolver knows is still untried for this request.
  bool _hasUntriedEndpoint(Set<String> attempted) => _resolver.knownEndpoints
      .any((endpoint) => !attempted.contains(endpoint.id));

  /// Refuses a request that would carry the token over cleartext.
  ///
  /// Checked on every attempt rather than once per endpoint, so an endpoint
  /// that was permitted at construction cannot be reached over http after a
  /// later change, and so an absolute [request.path] cannot sidestep the check.
  void _enforceTransportPolicy(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !transportPolicy.permitsUri(uri)) {
      throw const TransportPolicyException(
        'refusing to send credentials over a transport the policy forbids',
      );
    }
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
