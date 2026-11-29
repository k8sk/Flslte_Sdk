import '../core/config/constants/business_constants.dart';
import '../core/config/constants/response_keys.dart';
import '../core/utils/json_read.dart';

/// A discount code as validated by the panel.
class Coupon {
  factory Coupon.fromJson(Map<String, dynamic> json) => Coupon(
    id: JsonRead.integer(json[ResponseKey.resourceId]),
    code: JsonRead.text(json[ResponseKey.code]),
    name: JsonRead.text(json['name']),
    type: JsonRead.integer(json['type']),
    value: JsonRead.integer(json['value']),
    show: JsonRead.boolean(json['show']),
    limitUse: JsonRead.integerOrNull(json['limit_use']),
    limitUsePerUser: JsonRead.integerOrNull(json['limit_use_with_user']),
    limitPlanIds: JsonRead.stringList(json['limit_plan_ids']),
    limitPeriods: JsonRead.stringList(json['limit_period']),
    startedAt: JsonRead.timestamp(json['started_at']),
    endedAt: JsonRead.timestamp(json['ended_at']),
  );

  const Coupon({
    required this.id,
    required this.code,
    required this.name,
    required this.type,
    required this.value,
    required this.show,
    this.limitUse,
    this.limitUsePerUser,
    this.limitPlanIds = const <String>[],
    this.limitPeriods = const <String>[],
    this.startedAt,
    this.endedAt,
  });

  final int id;
  final String code;
  final String name;

  /// Either `CouponType.fixedAmount` (value is cents) or
  /// `CouponType.percentage` (value is a percentage).
  final int type;

  final int value;
  final bool show;
  final int? limitUse;
  final int? limitUsePerUser;
  final List<String> limitPlanIds;
  final List<String> limitPeriods;
  final DateTime? startedAt;
  final DateTime? endedAt;

  bool get isFixedAmount => type == CouponType.fixedAmount;

  bool get isPercentage => type == CouponType.percentage;

  /// Discount applied to [amountCents], capped at the amount itself.
  int discountFor(int amountCents) {
    final raw = isPercentage ? (amountCents * value / 100).round() : value;
    return raw > amountCents ? amountCents : raw;
  }
}
