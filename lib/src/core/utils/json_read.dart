/// Null-safe readers for panel JSON payloads.
///
/// Panels are inconsistent about numeric vs string types and about `null`
/// vs `0` for "unset", so every accessor is total: it never throws and
/// always returns a usable value.
abstract final class JsonRead {
  static Map<String, dynamic>? asMap(Object? value) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return value.map((key, item) => MapEntry(key.toString(), item));
    }
    return null;
  }

  static List<Map<String, dynamic>> asMapList(Object? value) {
    if (value is! List) {
      return const <Map<String, dynamic>>[];
    }
    return value.map(asMap).whereType<Map<String, dynamic>>().toList();
  }

  static String text(Object? value, {String fallback = ''}) {
    if (value is String) {
      return value;
    }
    if (value is num || value is bool) {
      return value.toString();
    }
    return fallback;
  }

  static String? textOrNull(Object? value) => readText(value);

  static String? readText(Object? value) {
    if (value is String) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    if (value is num || value is bool) {
      return value.toString();
    }
    return null;
  }

  static int integer(Object? value, {int fallback = 0}) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.round();
    }
    if (value is String) {
      return int.tryParse(value.trim()) ?? fallback;
    }
    return fallback;
  }

  static int? integerOrNull(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.round();
    }
    if (value is String) {
      return int.tryParse(value.trim());
    }
    return null;
  }

  static double decimal(Object? value, {double fallback = 0}) {
    if (value is double) {
      return value;
    }
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      return double.tryParse(value.trim()) ?? fallback;
    }
    return fallback;
  }

  static double? decimalOrNull(Object? value) {
    if (value is double) {
      return value;
    }
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      return double.tryParse(value.trim());
    }
    return null;
  }

  static bool boolean(Object? value, {bool fallback = false}) {
    if (value is bool) {
      return value;
    }
    if (value is num) {
      return value != 0;
    }
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true' || normalized == '1') {
        return true;
      }
      if (normalized == 'false' || normalized == '0' || normalized.isEmpty) {
        return false;
      }
    }
    return fallback;
  }

  static int booleanToInt(bool value) => value ? 1 : 0;

  /// Converts a Unix timestamp in seconds to [DateTime].
  ///
  /// `null`, `0` and negative values all mean "not set" and decode to `null`.
  static DateTime? timestamp(Object? value) {
    final seconds = integerOrNull(value);
    if (seconds == null || seconds <= 0) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  }

  static List<String> stringList(Object? value) {
    if (value is! List) {
      return const <String>[];
    }
    return value.map(readText).whereType<String>().toList(growable: false);
  }

  /// True when the value is present but carries no parsable number.
  ///
  /// XBoard replaces an exhausted `capacity_limit` with a localised string such
  /// as `Sold out`, so a numeric read alone cannot distinguish "unset" from
  /// "sold out".
  static bool isTextual(Object? value) =>
      value is String && int.tryParse(value.trim()) == null;
}
