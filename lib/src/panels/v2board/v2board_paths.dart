import '../api_paths.dart';

/// Endpoint inventory for V2Board.
///
/// Paths mirror `app/Http/Routes/V1/*` of the panel; each appears exactly once.
/// Endpoints that V2Board does not implement are still declared so that the
/// matching API class can report `UnsupportedOperationException` instead of
/// guessing a URL.
class V2boardPaths implements ApiPaths {
  const V2boardPaths();

  static const String _v1 = '/api/v1';

  @override
  String get guestConfig => '$_v1/guest/comm/config';

  @override
  String get authLogin => '$_v1/passport/auth/login';

  @override
  String get authRegister => '$_v1/passport/auth/register';

  @override
  String get authForget => '$_v1/passport/auth/forget';

  @override
  String get authQuickLoginUrl => '$_v1/passport/auth/getQuickLoginUrl';

  @override
  String get authSendEmailCode => '$_v1/passport/comm/sendEmailVerify';

  @override
  String get userInfo => '$_v1/user/info';

  @override
  String get userStat => '$_v1/user/getStat';

  @override
  String get userSubscribe => '$_v1/user/getSubscribe';

  @override
  String get userUpdate => '$_v1/user/update';

  @override
  String get userChangePassword => '$_v1/user/changePassword';

  @override
  String get userResetSecurity => '$_v1/user/resetSecurity';

  @override
  String get userTransfer => '$_v1/user/transfer';

  @override
  String get userSessions => '$_v1/user/getActiveSession';

  @override
  String get userRemoveSession => '$_v1/user/removeActiveSession';

  @override
  String get userUnbindTelegram => '$_v1/user/unbindTelegram';

  @override
  String get userConfig => '$_v1/user/comm/config';

  @override
  String get planFetch => '$_v1/user/plan/fetch';

  @override
  String get orderFetch => '$_v1/user/order/fetch';

  @override
  String get orderDetail => '$_v1/user/order/detail';

  @override
  String get orderSave => '$_v1/user/order/save';

  @override
  String get orderCheckout => '$_v1/user/order/checkout';

  @override
  String get orderCheck => '$_v1/user/order/check';

  @override
  String get orderCancel => '$_v1/user/order/cancel';

  @override
  String get orderPaymentMethods => '$_v1/user/order/getPaymentMethod';

  @override
  String get couponCheck => '$_v1/user/coupon/check';

  @override
  String get giftCardRedeem => '$_v1/user/redeemgiftcard';

  @override
  String get inviteFetch => '$_v1/user/invite/fetch';

  @override
  String get inviteSave => '$_v1/user/invite/save';

  @override
  String get inviteDetails => '$_v1/user/invite/details';

  @override
  String get noticeFetch => '$_v1/user/notice/fetch';

  @override
  String get ticketFetch => '$_v1/user/ticket/fetch';

  @override
  String get ticketSave => '$_v1/user/ticket/save';

  @override
  String get ticketReply => '$_v1/user/ticket/reply';

  @override
  String get ticketClose => '$_v1/user/ticket/close';

  @override
  String get ticketWithdraw => '$_v1/user/ticket/withdraw';

  @override
  String get knowledgeFetch => '$_v1/user/knowledge/fetch';

  @override
  String get trafficLog => '$_v1/user/stat/getTrafficLog';

  @override
  String get userNewPeriod => '$_v1/user/newPeriod';

  /// `getQuickLoginUrl` is intentionally absent: the panel reads the token
  /// from the `Authorization` header, so it must travel the authenticated path
  /// for the interceptor to attach it.
  @override
  Set<String> get publicPaths => const <String>{
    '$_v1/guest/comm/config',
    '$_v1/passport/auth/login',
    '$_v1/passport/auth/register',
    '$_v1/passport/auth/forget',
    '$_v1/passport/comm/sendEmailVerify',
  };
}
