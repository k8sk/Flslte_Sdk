import '../../../contracts/auth_api.dart';
import '../../../core/config/constants/response_keys.dart';
import '../../../core/http/http_request.dart';
import '../../../models/auth_result.dart';
import '../../../models/captcha_answer.dart';
import '../../panel_context.dart';

/// Authentication endpoints of V2Board.
class V2boardAuthApi implements AuthApi {
  const V2boardAuthApi(this._context);

  final PanelContext _context;

  @override
  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    final payload = await _context.postPayload(
      _context.paths.authLogin,
      body: <String, dynamic>{
        RequestKey.email: email.trim(),
        RequestKey.password: password,
      },
    );
    return _context.requireAuthResult(_context.asMap(payload));
  }

  @override
  Future<AuthResult> register({
    required String email,
    required String password,
    String? emailCode,
    String? inviteCode,
    CaptchaAnswer? captcha,
  }) async {
    final body = <String, dynamic>{
      RequestKey.email: email.trim(),
      RequestKey.password: password,
      if (emailCode != null && emailCode.isNotEmpty)
        RequestKey.emailCode: emailCode,
      if (inviteCode != null && inviteCode.isNotEmpty)
        RequestKey.inviteCode: inviteCode,
    };
    final payload = await _context.postPayload(
      _context.paths.authRegister,
      body: captcha?.applyTo(body) ?? body,
    );
    return _context.requireAuthResult(_context.asMap(payload));
  }

  @override
  Future<void> sendEmailVerifyCode({
    required String email,
    CaptchaAnswer? captcha,
    bool? isPasswordReset,
  }) async {
    final body = <String, dynamic>{
      RequestKey.email: email.trim(),
      if (isPasswordReset != null) RequestKey.isForget: isPasswordReset ? 1 : 0,
    };
    await _context.postVoid(
      _context.paths.authSendEmailCode,
      body: captcha?.applyTo(body) ?? body,
    );
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String emailCode,
    required String newPassword,
  }) async {
    await _context.postVoid(
      _context.paths.authForget,
      body: <String, dynamic>{
        RequestKey.email: email.trim(),
        RequestKey.emailCode: emailCode,
        RequestKey.password: newPassword,
      },
    );
  }

  @override
  Future<String> createQuickLoginUrl({String? redirect}) async {
    final envelope = await _context.send(
      HttpRequest.post(
        _context.paths.authQuickLoginUrl,
        body: <String, dynamic>{
          if (redirect != null && redirect.isNotEmpty)
            RequestKey.redirect: redirect,
        },
      ),
    );
    return _context.requireText(envelope.data);
  }
}
