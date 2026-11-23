import '../config/constants/response_keys.dart';

/// Extracts a human readable message from a panel error payload.
///
/// Both panels answer failures with `message`; XBoard additionally nests
/// validation details under `errors` and, for a few endpoints, returns
/// `message` as a two element list. All shapes collapse to one string here so
/// that no caller has to branch on the body structure.
abstract final class ErrorMessageReader {
  static String? read(Object? body) {
    if (body is String) {
      final text = body.trim();
      return text.isEmpty ? null : text;
    }
    if (body is! Map) {
      return null;
    }
    final fromMessage = _fromMessage(body[ResponseKey.message]);
    if (fromMessage != null) {
      return fromMessage;
    }
    final errors = body[ResponseKey.errors];
    if (errors is Map && errors.isNotEmpty) {
      return _fromMessage(errors.values.first);
    }
    return _fromMessage(body[ResponseKey.error]);
  }

  static String? _fromMessage(Object? value) {
    if (value is String) {
      final text = value.trim();
      return text.isEmpty ? null : text;
    }
    if (value is List && value.isNotEmpty) {
      final last = value.last;
      return last is String && last.trim().isNotEmpty ? last.trim() : null;
    }
    if (value is Map) {
      return _fromMessage(value[ResponseKey.message]);
    }
    return null;
  }
}
