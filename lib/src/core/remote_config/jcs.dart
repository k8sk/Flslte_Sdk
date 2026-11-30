import 'dart:convert';

/// RFC 8785 JSON Canonicalization Scheme.
///
/// The publisher signs the canonical byte sequence of a manifest, so both sides
/// must serialise it identically or every signature fails. Plain `jsonEncode`
/// is not enough: key order depends on insertion order and number formatting
/// depends on the Dart runtime.
///
/// The rules implemented here are the ones that matter for a config manifest:
/// object keys sorted by UTF-16 code units, no insignificant whitespace, and
/// ES6 number serialisation (`1000` not `1e3`, `-0` becomes `0`).
abstract final class Jcs {
  /// Canonical UTF-8 bytes of [value].
  static List<int> canonicalBytes(Object? value) =>
      utf8.encode(canonicalString(value));

  /// Canonical JSON text of [value].
  static String canonicalString(Object? value) {
    final buffer = StringBuffer();
    _write(buffer, value);
    return buffer.toString();
  }

  static void _write(StringBuffer out, Object? value) {
    if (value == null) {
      out.write('null');
      return;
    }
    if (value is bool) {
      out.write(value ? 'true' : 'false');
      return;
    }
    if (value is num) {
      out.write(_number(value));
      return;
    }
    if (value is String) {
      out.write(jsonEncode(value));
      return;
    }
    if (value is List) {
      out.write('[');
      for (var i = 0; i < value.length; i++) {
        if (i > 0) {
          out.write(',');
        }
        _write(out, value[i]);
      }
      out.write(']');
      return;
    }
    if (value is Map) {
      _writeMap(out, value);
      return;
    }
    throw ArgumentError('JCS cannot serialise ${value.runtimeType}');
  }

  static void _writeMap(StringBuffer out, Map<dynamic, dynamic> map) {
    final keys = map.keys.map((k) => k.toString()).toList()..sort();
    out.write('{');
    for (var i = 0; i < keys.length; i++) {
      if (i > 0) {
        out.write(',');
      }
      final key = keys[i];
      out.write(jsonEncode(key));
      out.write(':');
      _write(out, map[key]);
    }
    out.write('}');
  }

  /// ES6 `Number::toString` for the values a manifest can carry.
  ///
  /// Integers print plainly; doubles use the shortest round-trippable form and
  /// never exponential notation for the magnitude range configs use, which is
  /// what RFC 8785 requires.
  static String _number(num value) {
    if (value is int) {
      return value.toString();
    }
    final doubleValue = value.toDouble();
    if (!doubleValue.isFinite) {
      throw ArgumentError('JCS cannot serialise a non-finite number');
    }
    if (doubleValue == doubleValue.truncate() &&
        doubleValue.abs() < 9007199254740992) {
      final asInt = doubleValue.toInt();
      // Render -0 as 0, as the spec requires.
      return asInt == 0 ? '0' : asInt.toString();
    }
    // toString() already produces the shortest representation that round-trips.
    final text = doubleValue.toString();
    return text.contains('e') ? _expandExponent(text) : text;
  }

  /// Expands Dart's `1.5e-7` form into plain decimal, which JCS requires.
  static String _expandExponent(String source) {
    final match = RegExp(
      r'^([+-]?)(\d+)(?:\.(\d+))?e([+-]?\d+)$',
    ).firstMatch(source);
    if (match == null) {
      return source;
    }
    final sign = match.group(1) == '-' ? '-' : '';
    final whole = match.group(2)!;
    final fraction = match.group(3) ?? '';
    final exponent = int.parse(match.group(4)!);
    final digits = '$whole$fraction';
    final point = whole.length + exponent;
    if (point <= 0) {
      return '${sign}0.${'0' * -point}$digits';
    }
    if (point >= digits.length) {
      return '$sign$digits${'0' * (point - digits.length)}';
    }
    return '$sign${digits.substring(0, point)}.${digits.substring(point)}';
  }
}
