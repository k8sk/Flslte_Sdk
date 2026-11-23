import '../models/auth_result.dart';
import '../models/captcha_answer.dart';

/// Registration, login and password recovery.
abstract interface class AuthApi {
  /// Authenticates with email and password.
  ///
  /// Throws `AuthException` when the credentials are rejected and
  /// `ApiException` for any other panel-side failure.
  Future<AuthResult> login({required String email, required String password});

  /// Registers a new account and returns the freshly issued credentials.
  ///
  /// [emailCode] is required when the panel enforces email verification and
  /// [inviteCode] when it enforces invitation codes; both are validated by the
  /// panel, not by the SDK.
  Future<AuthResult> register({
    required String email,
    required String password,
    String? emailCode,
    String? inviteCode,
    CaptchaAnswer? captcha,
  });

  /// Sends a six digit verification code to [email].
  Future<void> sendEmailVerifyCode({
    required String email,
    CaptchaAnswer? captcha,
    bool? isPasswordReset,
  });

  /// Resets the password using a previously emailed verification code.
  Future<void> resetPassword({
    required String email,
    required String emailCode,
    required String newPassword,
  });

  /// Builds a one-time login URL that signs the user in without a password.
  Future<String> createQuickLoginUrl({String? redirect});
}
