/// Field names of the JSON payloads returned by the panels.
abstract final class ResponseKey {
  static const String status = 'status';
  static const String success = 'success';
  static const String message = 'message';
  static const String data = 'data';
  static const String error = 'error';
  static const String errors = 'errors';
  static const String total = 'total';
  static const String statusSuccess = 'success';
  static const String type = 'type';
  static const String pagination = 'pagination';
  static const String autoRenewal = 'auto_renewal';
  static const String sessionId = 'session_id';
  static const String tradeNo = 'trade_no';
  static const String planId = 'plan_id';
  static const String period = 'period';
  static const String remindExpire = 'remind_expire';
  static const String remindTraffic = 'remind_traffic';

  /// Access token issued by the login and register endpoints.
  static const String authData = 'auth_data';
  static const String isAdmin = 'is_admin';
}

/// Captcha payload field names consumed by registration and login flows.
abstract final class CaptchaField {
  static const String recaptcha = 'recaptcha_data';
  static const String turnstile = 'turnstile_token';
  static const String recaptchaV3 = 'recaptcha_v3_token';
}

/// Request body and query field names the panels expect.
///
/// Kept beside [ResponseKey] because both describe the same wire contract: a
/// name that drifts from the panel silently sends nothing.
abstract final class RequestKey {
  static const String email = 'email';
  static const String password = 'password';
  static const String emailCode = 'email_code';
  static const String inviteCode = 'invite_code';
  static const String oldPassword = 'old_password';
  static const String newPassword = 'new_password';

  static const String planId = 'plan_id';
  static const String period = 'period';
  static const String couponCode = 'coupon_code';
  static const String tradeNo = 'trade_no';
  static const String depositAmount = 'deposit_amount';
  static const String paymentMethodId = 'method_id';

  static const String code = 'code';
  static const String current = 'current';
  static const String pageSize = 'page_size';
  static const String language = 'language';
  static const String keyword = 'keyword';

  static const String subject = 'subject';
  static const String message = 'message';
  static const String level = 'level';
  static const String ticketId = 'id';
  static const String withdrawMethod = 'withdraw_method';
  static const String withdrawAccount = 'withdraw_account';

  static const String sessionId = 'session_id';
  static const String transferAmount = 'transfer_amount';
  static const String remindExpire = 'remind_expire';
  static const String remindTraffic = 'remind_traffic';
  static const String autoRenewal = 'auto_renewal';
}
