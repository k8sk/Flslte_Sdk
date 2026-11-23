import '../core/config/constants/response_keys.dart';

/// Captcha payload accepted by registration, login and email-code endpoints.
///
/// Exactly one field is populated, matching the `captcha_type` announced by
/// the panel configuration.
class CaptchaAnswer {
  const CaptchaAnswer._(this._field, this._value);

  const CaptchaAnswer.recaptcha(String token)
    : this._(CaptchaField.recaptcha, token);

  const CaptchaAnswer.turnstile(String token)
    : this._(CaptchaField.turnstile, token);

  const CaptchaAnswer.recaptchaV3(String token)
    : this._(CaptchaField.recaptchaV3, token);

  final String _field;
  final String _value;

  /// Field name expected by the panel.
  String get field => _field;

  String get value => _value;

  /// Merges this answer into a request body.
  Map<String, dynamic> applyTo(Map<String, dynamic> body) => <String, dynamic>{
    ...body,
    _field: _value,
  };
}
