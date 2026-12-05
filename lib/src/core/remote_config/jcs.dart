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

  /// ECMAScript `Number::toString`, as RFC 8785 §3.2.2.3 requires.
  ///
  /// The rule is not "always expand" or "never expand": ECMAScript uses plain
  /// decimal only in `1e-7 < |x| < 1e21`, and otherwise writes exponent form
  /// with an explicit `+` for positive exponents. `1.5e-7` therefore stays
  /// `1.5e-7`, `1e21` becomes `1e+21`, while `0.000001` stays plain.
  static String _number(num value) {
    if (value is int) {
      return value.toString();
    }
    final doubleValue = value.toDouble();
    if (!doubleValue.isFinite) {
      throw ArgumentError('JCS cannot serialise a non-finite number');
    }
    if (doubleValue == 0) {
      // Also covers -0.0, which ECMAScript renders as "0".
      return '0';
    }
    // Integers within the safe range print without a decimal point.
    if (doubleValue == doubleValue.truncate() &&
        doubleValue.abs() < 9007199254740992) {
      return doubleValue.toInt().toString();
    }
    final shortest = _shortestDigits(doubleValue);
    final magnitude = _decimalExponent(doubleValue);
    return _ecmaFormat(shortest, magnitude, doubleValue.isNegative);
  }

  /// The shortest digit string that round-trips, plus its decimal exponent.
  ///
  /// Dart's `toString` already produces the shortest round-tripping
  /// representation, so it is used as the source rather than re-deriving
  /// shortest-digit output from first principles.
  static String _shortestDigits(double value) {
    final text = value.abs().toString();
    final exponentMatch = RegExp(
      r'^(\d)(?:\.(\d+))?e([+-]?\d+)$',
    ).firstMatch(text);
    if (exponentMatch != null) {
      final whole = exponentMatch.group(1)!;
      final fraction = exponentMatch.group(2) ?? '';
      return '$whole$fraction';
    }
    // Dart appends ".0" to an integral double; drop it so it does not count as
    // a significant digit.
    final dot = text.indexOf('.');
    if (dot >= 0 && text.substring(dot + 1).split('').every((c) => c == '0')) {
      return text.substring(0, dot);
    }
    return text.replaceFirst('.', '');
  }

  /// Decimal exponent `n` such that the value is `d.ddd × 10^n`.
  static int _decimalExponent(double value) {
    final text = value.abs().toString();
    final exponentMatch = RegExp(
      r'^(\d)(?:\.(\d+))?e([+-]?\d+)$',
    ).firstMatch(text);
    if (exponentMatch != null) {
      return int.parse(exponentMatch.group(3)!);
    }
    final dot = text.indexOf('.');
    if (dot < 0) {
      // A plain integer string such as "1" or "1000": exponent is length-1.
      return text.length - 1;
    }
    final leading = RegExp(r'^0*').firstMatch(text)!.group(0)!;
    if (leading.length == text.length - 1) {
      // All zeros before the dot (e.g. "0.0001"): count zeros after the dot.
      final fraction = text.substring(2);
      final zeros = RegExp(r'^0*').firstMatch(fraction)!.group(0)!;
      return -(zeros.length + 1);
    }
    // A trailing ".0" is not significant, so it does not shift the exponent.
    return dot - 1;
  }

  /// Formats [digits] with decimal exponent [exponent] per ECMAScript rules.
  static String _ecmaFormat(String digits, int exponent, bool negative) {
    final sign = negative ? '-' : '';
    final length = digits.length;
    if (exponent >= -6 && exponent < 21) {
      if (exponent >= length - 1) {
        // Integer with trailing zeros: "1" + "000".
        return '$sign$digits${'0' * (exponent - length + 1)}';
      }
      if (exponent >= 0) {
        final split = exponent + 1;
        return '$sign${digits.substring(0, split)}.${digits.substring(split)}';
      }
      return '${sign}0.${'0' * (-exponent - 1)}$digits';
    }
    final head = digits.substring(0, 1);
    final tail = length > 1 ? '.${digits.substring(1)}' : '';
    final expSign = exponent < 0 ? '-' : '+';
    return '$sign$head${tail}e$expSign${exponent.abs()}';
  }
}
