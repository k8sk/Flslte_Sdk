/// Endpoint inventory for one panel.
///
/// Every path used by the SDK appears exactly once, so business code never
/// contains URL literals.
abstract interface class ApiPaths {
  String get guestConfig;
  String get authLogin;
  String get authRegister;
  String get authForget;
  String get authQuickLoginUrl;
  String get authSendEmailCode;

  String get userInfo;
  String get userStat;
  String get userSubscribe;
  String get userUpdate;
  String get userChangePassword;
  String get userResetSecurity;
  String get userTransfer;
  String get userSessions;
  String get userRemoveSession;

  /// Unbinds Telegram. `null` when the panel has no such endpoint, which is
  /// what `PanelCapabilities.supportsTelegramUnbind` reports.
  String? get userUnbindTelegram;
  String get userConfig;

  String get planFetch;

  String get orderFetch;
  String get orderDetail;
  String get orderSave;
  String get orderCheckout;
  String get orderCheck;
  String get orderCancel;
  String get orderPaymentMethods;

  String get couponCheck;

  /// Gift-card redemption. Both panels expose one; the body field differs.
  String get giftCardRedeem;

  String get inviteFetch;
  String get inviteSave;
  String get inviteDetails;

  String get noticeFetch;

  String get ticketFetch;
  String get ticketSave;
  String get ticketReply;
  String get ticketClose;
  String get ticketWithdraw;

  String get knowledgeFetch;
  String get trafficLog;

  /// Renews an exhausted subscription. `null` when the panel has no such
  /// endpoint, which is what `PanelCapabilities.supportsNewPeriod` reports.
  String? get userNewPeriod;

  /// Paths reachable without an access token. Matched exactly.
  Set<String> get publicPaths;
}
