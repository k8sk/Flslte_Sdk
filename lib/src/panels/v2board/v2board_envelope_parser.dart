import '../../core/config/constants/response_keys.dart';
import '../../core/response/api_envelope.dart';
import '../../core/response/envelope_parser.dart';
import '../../core/utils/json_read.dart';

/// Envelope parser for V2Board.
///
/// Shape: `{data: ...}` on success and `{message: "..."}` on failure. V2Board
/// reports every business error as HTTP 500, therefore a body carrying only a
/// `message` key is treated as a failed envelope even when the status code was
/// 200.
class V2boardEnvelopeParser implements EnvelopeParser {
  const V2boardEnvelopeParser();

  @override
  ApiEnvelope<Object?> parse(Object? body) {
    final map = JsonRead.asMap(body);
    if (map == null) {
      return ApiEnvelope<Object?>(isSuccess: body != null, data: body);
    }
    if (map.containsKey(ResponseKey.data)) {
      return ApiEnvelope<Object?>(
        isSuccess: true,
        data: map[ResponseKey.data],
        message: JsonRead.textOrNull(map[ResponseKey.message]),
      );
    }
    return ApiEnvelope<Object?>(
      isSuccess: false,
      message: JsonRead.textOrNull(map[ResponseKey.message]),
    );
  }

  @override
  String? extractErrorMessage(Object? body) {
    final map = JsonRead.asMap(body);
    if (map == null) {
      return JsonRead.readText(body);
    }
    return JsonRead.textOrNull(map[ResponseKey.message]);
  }
}
