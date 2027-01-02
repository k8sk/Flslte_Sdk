import '../core/config/constants/price_format.dart';
import '../core/config/error_messages.dart';
import '../core/error/flslte_exception.dart';
import '../core/http/http_client.dart';
import '../core/http/http_request.dart';
import '../core/logging/sdk_logger.dart';
import '../core/network/retry_safety.dart';
import '../core/response/api_envelope.dart';
import '../core/utils/json_read.dart';
import '../models/auth_result.dart';
import 'api_paths.dart';
import 'path_safety.dart';

/// Shared collaborators and response helpers for one panel's API classes.
class PanelContext {
  const PanelContext({
    required this.client,
    required this.paths,
    required this.priceFormat,
    required this.messages,
    required this.logger,
    this.retrySafety = const <String, RetrySafety>{},
  });

  final HttpClient client;
  final ApiPaths paths;
  final PriceFormat priceFormat;
  final SdkErrorMessages messages;
  final SdkLogger logger;

  /// Retry classification per path, so every helper below tags its request.
  final Map<String, RetrySafety> retrySafety;

  Future<ApiEnvelope<Object?>> send(HttpRequest request) =>
      client.send(request);

  /// GET returning the payload, throwing when it is absent.
  Future<Object?> getPayload(String path, {Map<String, dynamic>? query}) async {
    final envelope = await client.send(
      HttpRequest.get(path, query: query, retrySafety: _safetyOf(path)),
    );
    return envelope.requireData(messages.emptyResponse);
  }

  /// POST returning the payload, throwing when it is absent.
  Future<Object?> postPayload(String path, {Object? body}) async {
    final envelope = await client.send(
      HttpRequest.post(path, body: body, retrySafety: _safetyOf(path)),
    );
    return envelope.requireData(messages.emptyResponse);
  }

  /// POST where the payload is irrelevant (`{data: true}` acknowledgements).
  ///
  /// The envelope is still checked so a panel reporting failure through
  /// `{data: false}` is not silently treated as success.
  Future<void> postVoid(String path, {Object? body}) async {
    final envelope = await client.send(
      HttpRequest.post(path, body: body, retrySafety: _safetyOf(path)),
    );
    if (!envelope.isSuccess) {
      throw ApiException(envelope.message ?? messages.requestFailed);
    }
  }

  /// POST whose success payload must be the boolean `true`.
  ///
  /// V2Board answers gift-card redemption with `{data: true}` and can answer
  /// HTTP 200 with `{data: false, message}`; treating any envelope carrying a
  /// `data` key as success would report a rejected code as redeemed.
  Future<void> postTrue(String path, {Object? body}) async {
    final envelope = await client.send(
      HttpRequest.post(path, body: body, retrySafety: _safetyOf(path)),
    );
    if (!envelope.isSuccess || envelope.data != true) {
      throw ApiException(envelope.message ?? messages.requestFailed);
    }
  }

  /// Posts a write whose success payload is a result object, not `true`.
  ///
  /// XBoard answers a successful gift-card redemption with the reward summary
  /// (`{message, rewards, ...}`), so requiring `data == true` would report a
  /// real redemption as a failure. A `false` or missing payload still fails.
  Future<void> postAccepted(String path, {Object? body}) async {
    final envelope = await client.send(
      HttpRequest.post(path, body: body, retrySafety: _safetyOf(path)),
    );
    if (!envelope.isSuccess ||
        envelope.data == null ||
        envelope.data == false) {
      throw ApiException(envelope.message ?? messages.requestFailed);
    }
  }

  RetrySafety _safetyOf(String path) =>
      retrySafety[path] ?? safetyOfPath(paths, path);

  /// Request whose body sits outside the envelope contract.
  Future<Object?> sendRaw(HttpRequest request) => client.sendRaw(request);

  Map<String, dynamic> asMap(Object? payload) {
    final map = JsonRead.asMap(payload);
    if (map == null) {
      throw EnvelopeException(messages.malformedResponse);
    }
    return map;
  }

  List<Map<String, dynamic>> asMapList(Object? payload) =>
      JsonRead.asMapList(payload);

  /// Reads a string payload, failing with [EnvelopeException] when absent.
  String requireText(Object? payload) {
    final text = JsonRead.textOrNull(payload);
    if (text == null) {
      throw EnvelopeException(messages.malformedResponse);
    }
    return text;
  }

  /// Reads an integer payload, failing with [EnvelopeException] when absent.
  int requireInt(Object? payload) {
    final value = JsonRead.integerOrNull(payload);
    if (value == null) {
      throw EnvelopeException(messages.malformedResponse);
    }
    return value;
  }

  /// Fails with [EnvelopeException] when the panel returned no access token.
  AuthResult requireAuthResult(Map<String, dynamic> payload) =>
      AuthResult.tryFromJson(payload) ??
      (throw EnvelopeException(messages.emptyAccessToken));
}
