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

  /// The 32 character subscription secret returned by login and
  /// `getSubscribe`; never an API credential.
  static const String subscriptionToken = 'token';

  /// Invite and coupon codes on the wire.
  static const String code = 'code';

  /// Generic numeric identifier echoed by the detail endpoints.
  static const String resourceId = 'id';

  /// Fields of the ticket list and thread payloads.
  static const String subject = 'subject';
  static const String level = 'level';

  /// Fields of the session map V2Board keys by session GUID.
  static const String sessionUserAgent = 'ua';
  static const String sessionLoginAt = 'login_at';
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

  /// Marks the emailed code as a password-reset code. V2Board only.
  static const String isForget = 'isforget';

  static const String planId = 'plan_id';
  static const String period = 'period';
  static const String couponCode = 'coupon_code';
  static const String tradeNo = 'trade_no';
  static const String depositAmount = 'deposit_amount';

  /// Checkout payment method field. XBoard reads `$request->input('method')`
  /// (verified against the Xboard `User/OrderController`); the V2Board
  /// checkout contract is pinned by the mock in `catalog_flow_test.dart`.
  /// Not `method_id`.
  static const String paymentMethod = 'method';

  /// Stripe token forwarded by the checkout endpoint. Not the access token and
  /// not the subscription token; the name is the panel's.
  static const String stripeToken = 'token';

  static const String code = 'code';

  /// V2Board's older gift-card field. XBoard sends the same value as [code].
  static const String giftCard = 'giftcard';

  static const String current = 'current';
  static const String pageSize = 'page_size';

  /// Camel-case page size the V2Board notice endpoint reads.
  static const String noticePageSize = 'pageSize';

  static const String language = 'language';
  static const String keyword = 'keyword';

  /// Numeric filter, e.g. the order list status filter.
  static const String status = 'status';

  /// Generic numeric identifier used by the plan, ticket and knowledge
  /// detail endpoints.
  static const String resourceId = 'id';

  static const String subject = 'subject';
  static const String message = 'message';
  static const String level = 'level';
  static const String withdrawMethod = 'withdraw_method';
  static const String withdrawAccount = 'withdraw_account';

  static const String sessionId = 'session_id';
  static const String transferAmount = 'transfer_amount';
  static const String remindExpire = 'remind_expire';
  static const String remindTraffic = 'remind_traffic';
  static const String autoRenewal = 'auto_renewal';

  /// Redirect target of the quick login URL.
  static const String redirect = 'redirect';
}
