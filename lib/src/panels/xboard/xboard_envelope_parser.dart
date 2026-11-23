import '../../core/config/constants/response_keys.dart';
import '../../core/response/api_envelope.dart';
import '../../core/response/envelope_parser.dart';
import '../../core/utils/json_read.dart';

/// Envelope parser for XBoard.
///
/// Most endpoints answer `{status: "success" | "fail", message, data, error}`.
/// A few list endpoints (`notice/fetch`, `invite/details`) answer
/// `{data: [...], total: n}` with no `status` key, so a body carrying `data`
/// is treated as a successful payload.
class XboardEnvelopeParser implements EnvelopeParser {
  const XboardEnvelopeParser();

  @override
  ApiEnvelope<Object?> parse(Object? body) {
    final map = JsonRead.asMap(body);
    if (map == null) {
      return _wrapRaw(body);
    }
    final status = JsonRead.readText(map[ResponseKey.status]);
    if (status == null) {
      return _parseWithoutStatus(map);
    }
    return ApiEnvelope<Object?>(
      isSuccess: status == ResponseKey.statusSuccess,
      data: map[ResponseKey.data],
      message: JsonRead.textOrNull(map[ResponseKey.message]),
      errorCode: _errorCode(map[ResponseKey.error]),
    );
  }

  @override
  String? extractErrorMessage(Object? body) {
    final map = JsonRead.asMap(body);
    if (map == null) {
      return null;
    }
    final message = JsonRead.textOrNull(map[ResponseKey.message]);
    if (message != null) {
      return message;
    }
    return _errorText(map[ResponseKey.error]);
  }

  /// Handles the stateless `{data, total}` shape.
  ApiEnvelope<Object?> _parseWithoutStatus(Map<String, dynamic> map) {
    if (!map.containsKey(ResponseKey.data)) {
      return _wrapRaw(map);
    }
    final message = JsonRead.textOrNull(map[ResponseKey.message]);
    final hasError = message != null && map.containsKey(ResponseKey.error);
    return ApiEnvelope<Object?>(
      isSuccess: !hasError,
      data: map[ResponseKey.data],
      message: message,
      errorCode: _errorCode(map[ResponseKey.error]),
    );
  }

  ApiEnvelope<Object?> _wrapRaw(Object? body) =>
      ApiEnvelope<Object?>(isSuccess: body != null, data: body);

  int? _errorCode(Object? error) {
    if (error is List && error.isNotEmpty) {
      return JsonRead.integerOrNull(error.first);
    }
    if (error is num) {
      return error.round();
    }
    return null;
  }

  String? _errorText(Object? error) {
    if (error is List && error.length > 1) {
      return JsonRead.textOrNull(error[1]);
    }
    return JsonRead.textOrNull(error);
  }
}
