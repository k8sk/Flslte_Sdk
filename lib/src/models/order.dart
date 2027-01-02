import '../core/config/constants/business_constants.dart';
import '../core/config/constants/price_format.dart';
import '../core/config/constants/response_keys.dart';
import '../core/utils/json_read.dart';
import 'plan.dart';

/// An order as returned by the panel.
///
/// [deleted] fields (id/userId) are absent from the V2Board list endpoint;
/// [tradeNo] is therefore the stable identifier for both panels.
class Order {
  factory Order.fromJson(
    Map<String, dynamic> json, {
    required PriceFormat priceFormat,
  }) {
    final planJson = JsonRead.asMap(json['plan']);
    return Order(
      tradeNo: JsonRead.text(json[ResponseKey.tradeNo]),
      status: JsonRead.integer(json[ResponseKey.status]),
      type: JsonRead.integer(json['type']),
      period: JsonRead.text(json[ResponseKey.period]),
      totalAmountCents: JsonRead.integer(json['total_amount']),
      createdAt: JsonRead.timestamp(json['created_at']),
      id: JsonRead.integerOrNull(json[ResponseKey.resourceId]),
      planId: JsonRead.integerOrNull(json[ResponseKey.planId]),
      paymentId: JsonRead.integerOrNull(json['payment_id']),
      couponId: JsonRead.integerOrNull(json['coupon_id']),
      balanceAmountCents: JsonRead.integerOrNull(json['balance_amount']),
      depositAmountCents: JsonRead.integerOrNull(
        json[RequestKey.depositAmount],
      ),
      arrivedAmountCents: JsonRead.integerOrNull(json['get_amount']),
      bonusCents: JsonRead.integerOrNull(json['bounus']),
      handlingAmountCents: JsonRead.integerOrNull(json['handling_amount']),
      discountAmountCents: JsonRead.integerOrNull(json['discount_amount']),
      surplusAmountCents: JsonRead.integerOrNull(json['surplus_amount']),
      surplusCreditCents: JsonRead.integerOrNull(
        json['surplus_credit'] ?? json['refund_amount'],
      ),
      paidAt: JsonRead.timestamp(json['paid_at']),
      plan: planJson == null
          ? null
          : Plan.fromJson(planJson, priceFormat: priceFormat),
    );
  }

  const Order({
    required this.tradeNo,
    required this.status,
    required this.type,
    required this.period,
    required this.totalAmountCents,
    required this.createdAt,
    this.id,
    this.planId,
    this.paymentId,
    this.couponId,
    this.balanceAmountCents,
    this.depositAmountCents,
    this.arrivedAmountCents,
    this.bonusCents,
    this.handlingAmountCents,
    this.discountAmountCents,
    this.surplusAmountCents,
    this.surplusCreditCents,
    this.paidAt,
    this.plan,
  });

  final String tradeNo;
  final int status;
  final int type;
  final String period;
  final int totalAmountCents;
  final DateTime? createdAt;

  final int? id;
  final int? planId;
  final int? paymentId;
  final int? couponId;

  /// Balance applied to this order, in cents.
  final int? balanceAmountCents;

  /// Amount a top-up order asks for, in cents.
  final int? depositAmountCents;

  /// Amount a top-up order credits to the wallet, in cents.
  final int? arrivedAmountCents;

  /// Extra credit the panel adds to a top-up, in cents.
  final int? bonusCents;

  /// Gateway surcharge, in cents.
  final int? handlingAmountCents;

  /// Coupon and VIP discount, in cents.
  final int? discountAmountCents;

  /// Value carried over from a previous subscription, in cents.
  final int? surplusAmountCents;

  /// Amount returned to the wallet after an upgrade, in cents.
  final int? surplusCreditCents;

  final DateTime? paidAt;
  final Plan? plan;

  bool get isPending => status == OrderStatus.pending;

  bool get isOpen => status == OrderStatus.processing;

  bool get isTerminal => OrderStatus.terminal.contains(status);

  bool get isPaid => OrderStatus.isPaid(status);

  bool get isDeposit => period == OrderPeriod.deposit;
}
