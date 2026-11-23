import '../core/utils/json_read.dart';

/// Public site configuration used before login.
///
/// Both panels serve this from `guest/comm/config`; fields absent from a panel
/// keep their safe defaults.
class AppConfig {
  factory AppConfig.fromJson(Map<String, dynamic> json) => AppConfig(
    isEmailVerify: JsonRead.boolean(json['is_email_verify']),
    isInviteForce: JsonRead.boolean(json['is_invite_force']),
    isCaptcha: JsonRead.boolean(json['is_captcha']),
    tosUrl: JsonRead.textOrNull(json['tos_url']),
    appName: JsonRead.textOrNull(json['app_name']),
    appDescription: JsonRead.textOrNull(json['app_description']),
    appUrl: JsonRead.textOrNull(json['app_url']),
    logo: JsonRead.textOrNull(json['logo']),
    emailWhitelistSuffix: JsonRead.stringList(json['email_whitelist_suffix']),
    captchaType: JsonRead.textOrNull(json['captcha_type']),
    recaptchaSiteKey: JsonRead.textOrNull(json['recaptcha_site_key']),
    recaptchaV3SiteKey: JsonRead.textOrNull(json['recaptcha_v3_site_key']),
    recaptchaV3ScoreThreshold: JsonRead.decimalOrNull(
      json['recaptcha_v3_score_threshold'],
    ),
    turnstileSiteKey: JsonRead.textOrNull(json['turnstile_site_key']),
  );

  const AppConfig({
    required this.isEmailVerify,
    required this.isInviteForce,
    required this.isCaptcha,
    this.tosUrl,
    this.appName,
    this.appDescription,
    this.appUrl,
    this.logo,
    this.emailWhitelistSuffix = const <String>[],
    this.captchaType,
    this.recaptchaSiteKey,
    this.recaptchaV3SiteKey,
    this.recaptchaV3ScoreThreshold,
    this.turnstileSiteKey,
  });

  final bool isEmailVerify;
  final bool isInviteForce;
  final bool isCaptcha;
  final String? tosUrl;
  final String? appName;
  final String? appDescription;
  final String? appUrl;
  final String? logo;

  /// Accepted email domains; empty when no whitelist is configured.
  final List<String> emailWhitelistSuffix;

  /// `recaptcha`, `recaptcha-v3` or `turnstile`; `null` when disabled.
  final String? captchaType;

  final String? recaptchaSiteKey;
  final String? recaptchaV3SiteKey;
  final double? recaptchaV3ScoreThreshold;
  final String? turnstileSiteKey;

  bool get requiresEmailCode => isEmailVerify;

  bool get requiresInviteCode => isInviteForce;

  bool get hasEmailWhitelist => emailWhitelistSuffix.isNotEmpty;
}

/// Runtime switches read after login.
class UserConfig {
  factory UserConfig.fromJson(Map<String, dynamic> json) => UserConfig(
    isTelegramEnabled: JsonRead.boolean(json['is_telegram']),
    withdrawClosed: JsonRead.boolean(json['withdraw_close']),
    currency: JsonRead.text(json['currency'], fallback: 'CNY'),
    currencySymbol: JsonRead.text(json['currency_symbol'], fallback: '¥'),
    telegramDiscussLink: JsonRead.textOrNull(json['telegram_discuss_link']),
    stripePublishableKey: JsonRead.textOrNull(json['stripe_pk']),
    withdrawMethods: JsonRead.stringList(json['withdraw_methods']),
    commissionDistributionEnabled: JsonRead.boolean(
      json['commission_distribution_enable'],
    ),
    commissionLevelOne: JsonRead.integerOrNull(
      json['commission_distribution_l1'],
    ),
    commissionLevelTwo: JsonRead.integerOrNull(
      json['commission_distribution_l2'],
    ),
    commissionLevelThree: JsonRead.integerOrNull(
      json['commission_distribution_l3'],
    ),
  );

  const UserConfig({
    required this.isTelegramEnabled,
    required this.withdrawClosed,
    required this.currency,
    required this.currencySymbol,
    this.telegramDiscussLink,
    this.stripePublishableKey,
    this.withdrawMethods = const <String>[],
    this.commissionDistributionEnabled = false,
    this.commissionLevelOne,
    this.commissionLevelTwo,
    this.commissionLevelThree,
  });

  final bool isTelegramEnabled;
  final bool withdrawClosed;
  final String currency;
  final String currencySymbol;
  final String? telegramDiscussLink;
  final String? stripePublishableKey;
  final List<String> withdrawMethods;
  final bool commissionDistributionEnabled;
  final int? commissionLevelOne;
  final int? commissionLevelTwo;
  final int? commissionLevelThree;
}
