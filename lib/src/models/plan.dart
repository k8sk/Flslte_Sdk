import '../core/config/constants/business_constants.dart';
import '../core/config/constants/price_format.dart';
import '../core/config/constants/traffic_unit.dart';
import '../core/utils/price_codec.dart';
import 'plan_decoder.dart';

/// A purchasable plan.
///
/// Prices are integer cents, [transferEnableGb] is gigabytes and
/// [speedLimitMbps] is megabits per second (`null` or `0` means unlimited).
class Plan {
  /// Decodes one plan from a panel payload.
  ///
  /// Delegates to [PlanDecoder], which understands both the flat-column shape
  /// and XBoard's raw `prices` map.
  factory Plan.fromJson(
    Map<String, dynamic> json, {
    required PriceFormat priceFormat,
  }) => PlanDecoder.decode(json, priceFormat: priceFormat);

  const Plan({
    required this.id,
    required this.name,
    required this.transferEnableGb,
    required this.show,
    required this.sell,
    required this.renewalEnabled,
    required this.resetTrafficMethod,
    this.groupId,
    this.tags = const <String>[],
    this.content,
    this.speedLimitMbps,
    this.deviceLimit,
    this.capacityLimit,
    this.sort,
    this.monthlyCents,
    this.quarterlyCents,
    this.halfYearlyCents,
    this.yearlyCents,
    this.twoYearlyCents,
    this.threeYearlyCents,
    this.onetimeCents,
    this.resetTrafficCents,
  });

  final int id;
  final String name;
  final int transferEnableGb;
  final bool show;
  final bool sell;
  final bool renewalEnabled;

  /// One of [ResetTrafficMethod]; `followSystem` replaces a `null` payload.
  final int resetTrafficMethod;

  final int? groupId;
  final List<String> tags;
  final String? content;
  final int? speedLimitMbps;
  final int? deviceLimit;

  /// Remaining seats when the panel reports them; `soldOut` when exhausted.
  final int? capacityLimit;
  final int? sort;

  final int? monthlyCents;
  final int? quarterlyCents;
  final int? halfYearlyCents;
  final int? yearlyCents;
  final int? twoYearlyCents;
  final int? threeYearlyCents;
  final int? onetimeCents;
  final int? resetTrafficCents;

  bool get isSoldOut => capacityLimit == PlanCapacity.soldOut;

  bool get isUnlimitedSpeed => speedLimitMbps == null || speedLimitMbps == 0;

  /// Bytes granted by this plan, derived from [transferEnableGb].
  int get transferEnableBytes => transferEnableGb * TrafficUnit.bytesPerGb;

  /// Period key paired with its price, in the order the UI should render.
  Map<String, int> get pricesByPeriod => <String, int>{
    if (PriceCodec.isPurchasable(monthlyCents))
      OrderPeriod.monthly: monthlyCents!,
    if (PriceCodec.isPurchasable(quarterlyCents))
      OrderPeriod.quarterly: quarterlyCents!,
    if (PriceCodec.isPurchasable(halfYearlyCents))
      OrderPeriod.halfYearly: halfYearlyCents!,
    if (PriceCodec.isPurchasable(yearlyCents)) OrderPeriod.yearly: yearlyCents!,
    if (PriceCodec.isPurchasable(twoYearlyCents))
      OrderPeriod.twoYearly: twoYearlyCents!,
    if (PriceCodec.isPurchasable(threeYearlyCents))
      OrderPeriod.threeYearly: threeYearlyCents!,
    if (PriceCodec.isPurchasable(onetimeCents))
      OrderPeriod.onetime: onetimeCents!,
    if (PriceCodec.isPurchasable(resetTrafficCents))
      OrderPeriod.resetTraffic: resetTrafficCents!,
  };

  bool get hasAnyPrice => pricesByPeriod.isNotEmpty;
}
