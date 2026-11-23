/// Panel-independent business enumerations.
///
/// The numeric values mirror the panel payloads so that they can be used
/// directly for comparisons after decoding.
/// Order period keys as accepted by the order endpoints. These are the legacy
/// identifiers the panels still expect on input and return on output.
abstract final class OrderPeriod {
  static const String monthly = 'month_price';
  static const String quarterly = 'quarter_price';
  static const String halfYearly = 'half_year_price';
  static const String yearly = 'year_price';
  static const String twoYearly = 'two_year_price';
  static const String threeYearly = 'three_year_price';
  static const String onetime = 'onetime_price';
  static const String resetTraffic = 'reset_price';
  static const String deposit = 'deposit';

  static const List<String> purchasable = <String>[
    monthly,
    quarterly,
    halfYearly,
    yearly,
    twoYearly,
    threeYearly,
    onetime,
    resetTraffic,
  ];

  static const List<String> all = <String>[...purchasable, deposit];
}

/// Period keys used inside the XBoard `prices` map.
///
/// The panel stores prices under these identifiers and exposes them verbatim
/// through the raw `Plan` model, whereas order endpoints still speak
/// [OrderPeriod]. Keeping both sets here prevents the two vocabularies from
/// being conflated.
abstract final class PlanPriceKey {
  static const String monthly = 'monthly';
  static const String quarterly = 'quarterly';
  static const String halfYearly = 'half_yearly';
  static const String yearly = 'yearly';
  static const String twoYearly = 'two_yearly';
  static const String threeYearly = 'three_yearly';
  static const String onetime = 'onetime';
  static const String resetTraffic = 'reset_traffic';
}

/// Order lifecycle states shared by both panels.
abstract final class OrderStatus {
  static const int pending = 0;
  static const int processing = 1;
  static const int cancelled = 2;
  static const int completed = 3;
  static const int discounted = 4;

  static const List<int> terminal = <int>[cancelled, completed, discounted];
  static const List<int> blocking = <int>[pending, processing];

  /// True once the gateway has taken the money.
  ///
  /// `processing` counts as paid: the panel moves an order to that state only
  /// after the payment callback verified, and the subscription is being
  /// activated. `cancelled` and `discounted` are never paid.
  static bool isPaid(int status) => status == completed || status == processing;
}

/// Order kinds. `deposit` only exists on V2Board.
abstract final class OrderType {
  static const int purchase = 1;
  static const int renewal = 2;
  static const int upgrade = 3;
  static const int trafficReset = 4;
  static const int deposit = 9;
}

/// Payment instruction returned by the checkout endpoint.
abstract final class CheckoutType {
  static const int free = -1;
  static const int qrCode = 0;
  static const int redirect = 1;
  static const int synchronousPaid = 2;
}

/// Ticket lifecycle and priority.
abstract final class TicketStatus {
  static const int opening = 0;
  static const int closed = 1;
}

/// Whether the user still owes an answer.
abstract final class TicketReplyStatus {
  static const int awaitingStaff = 0;
  static const int answered = 1;
}

abstract final class TicketLevel {
  static const int low = 0;
  static const int medium = 1;
  static const int high = 2;

  static bool isValid(int level) =>
      level == low || level == medium || level == high;
}

/// Coupon discount kinds.
abstract final class CouponType {
  static const int fixedAmount = 1;
  static const int percentage = 2;
}

/// Traffic reset strategies. `followSystem` is an SDK sentinel for `null`.
abstract final class ResetTrafficMethod {
  static const int followSystem = -1;
  static const int firstDayOfMonth = 0;
  static const int monthly = 1;
  static const int never = 2;
  static const int firstDayOfYear = 3;
  static const int yearly = 4;
}

/// Answer for a plan whose capacity has been exhausted.
abstract final class PlanCapacity {
  static const int unlimited = -1;
  static const int soldOut = 0;
}

/// Invite link shapes used by the register page of each panel.
abstract final class InviteLinkTemplate {
  static const String xboard = '{baseUrl}/?code={code}';
  static const String v2board = '{baseUrl}/#/register?code={code}';
}

/// Locale identifiers accepted by `Content-Language`.
abstract final class SdkLocale {
  static const String zhCN = 'zh-CN';
  static const String zhTW = 'zh-TW';
  static const String enUS = 'en-US';
  static const String jaJP = 'ja-JP';
  static const String viVN = 'vi-VN';
  static const String koKR = 'ko-KR';
  static const String faIR = 'fa-IR';
}
