import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Wire field names the panels exchange. They belong in `RequestKey` /
/// `ResponseKey` / `CaptchaField`, never inline in an API implementation.
///
/// A name that drifts from the panel silently sends nothing, so an inline copy
/// is a defect the analyzer cannot see.
const _knownFieldNames = <String>{
  'trade_no',
  'plan_id',
  'period',
  'coupon_code',
  'deposit_amount',
  'method_id',
  'withdraw_method',
  'withdraw_account',
  'transfer_amount',
  'session_id',
  'old_password',
  'new_password',
  'email_code',
  'invite_code',
  'remind_expire',
  'remind_traffic',
  'auto_renewal',
  'page_size',
  'auth_data',
  'is_admin',
  'recaptcha_data',
  'turnstile_token',
  'recaptcha_v3_token',
};

/// Files allowed to spell the literals out: the constant classes themselves.
bool _exempt(String path) =>
    path.endsWith('constants/response_keys.dart') ||
    path.endsWith('constants/business_constants.dart');

Iterable<File> _dartFiles() => Directory('lib/src')
    .listSync(recursive: true)
    .whereType<File>()
    .where((file) => file.path.endsWith('.dart'));

String _normalise(String path) => path.replaceAll('\\', '/');

void main() {
  test('wire field names live in the constant classes', () {
    final offenders = <String>[];
    for (final file in _dartFiles()) {
      final path = _normalise(file.path);
      if (_exempt(path)) {
        continue;
      }
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('///')) {
          continue;
        }
        for (final name in _knownFieldNames) {
          if (line.contains("'$name'")) {
            offenders.add('$path:${i + 1} — inline field name "$name"');
          }
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('http status codes come from HttpConstants', () {
    final offenders = <String>[];
    final numericStatus = RegExp(r'statusCode\s*==\s*\d{3}');
    for (final file in _dartFiles()) {
      final path = _normalise(file.path);
      if (path.endsWith('constants/http_constants.dart')) {
        continue;
      }
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (numericStatus.hasMatch(lines[i])) {
          offenders.add('$path:${i + 1} — raw status code');
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('api paths are declared only in the path classes', () {
    final offenders = <String>[];
    final literalPath = RegExp(r"""'\s*/api/v\d/""");
    for (final file in _dartFiles()) {
      final path = _normalise(file.path);
      if (path.contains('_paths.dart')) {
        continue;
      }
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (literalPath.hasMatch(lines[i])) {
          offenders.add('$path:${i + 1} — literal endpoint path');
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test(
    'panel api files spell wire fields only through the constant classes',
    () {
      final allowed = _wireFieldValues();
      expect(
        allowed,
        isNotEmpty,
        reason: 'response_keys.dart must declare names',
      );

      final literal = RegExp(r"""'([a-zA-Z][a-zA-Z0-9_]*)'""");
      final offenders = <String>[];
      for (final file in _panelApiFiles()) {
        final path = _normalise(file.path);
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (line.trimLeft().startsWith('//')) {
            continue;
          }
          for (final match in literal.allMatches(line)) {
            final value = match.group(1)!;
            if (!allowed.contains(value)) {
              offenders.add('$path:${i + 1} — field literal "$value"');
            }
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    },
  );
}

/// Directory holding the API implementations of both panels, relative to the
/// package root.
const _panelApis = 'lib/src/panels';

/// Every wire field value the constant classes declare.
///
/// Parsed from `response_keys.dart` instead of copied, so a new constant is
/// accepted automatically and a drift between the classes and this test is
/// impossible.
Set<String> _wireFieldValues() {
  final source = File(
    'lib/src/core/config/constants/response_keys.dart',
  ).readAsStringSync();
  return RegExp(
    r"""=\s*'([^']+)'""",
  ).allMatches(source).map((match) => match.group(1)!).toSet();
}

Iterable<File> _panelApiFiles() => Directory(_panelApis)
    .listSync(recursive: true)
    .whereType<File>()
    .where((file) => file.path.endsWith('.dart'))
    .where((file) => _normalise(file.path).split('/').contains('apis'));
