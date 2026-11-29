import '../core/config/constants/business_constants.dart';
import '../core/config/constants/price_format.dart';
import '../core/config/constants/response_keys.dart';
import '../core/utils/json_read.dart';
import '../core/utils/price_codec.dart';
import 'plan.dart';

/// Builds [Plan] instances from the two payload shapes the panels emit.
///
/// Kept out of `plan.dart` so the model stays a plain value type and both
/// decoders can share the common field reads.
abstract final class PlanDecoder {
  /// Decodes one plan.
  ///
  /// - **Plan resource** (`plan/fetch`, order detail): flat `month_price`
  ///   columns already scaled by the panel, priced in cents.
  /// - **Raw model** (`getSubscribe.plan`): XBoard emits its `prices` map in
  ///   decimal yuan, V2Board emits the same flat columns.
  ///
  /// The `prices` map is read first and scaled by 100, because it is always
  /// decimal currency regardless of [priceFormat].
  static Plan decode(
    Map<String, dynamic> json, {
    required PriceFormat priceFormat,
  }) {
    final rawPrices = JsonRead.asMap(json['prices']);
    if (rawPrices != null && rawPrices.isNotEmpty) {
      return _fromRawModel(json, rawPrices);
    }
    return _fromFlatColumns(json, priceFormat);
  }

  /// Raw XBoard model: `prices` holds decimal yuan.
  static Plan _fromRawModel(
    Map<String, dynamic> json,
    Map<String, dynamic> prices,
  ) => _build(
    json,
    monthly: _rawPrice(prices[PlanPriceKey.monthly]),
    quarterly: _rawPrice(prices[PlanPriceKey.quarterly]),
    halfYearly: _rawPrice(prices[PlanPriceKey.halfYearly]),
    yearly: _rawPrice(prices[PlanPriceKey.yearly]),
    twoYearly: _rawPrice(prices[PlanPriceKey.twoYearly]),
    threeYearly: _rawPrice(prices[PlanPriceKey.threeYearly]),
    onetime: _rawPrice(prices[PlanPriceKey.onetime]),
    resetTraffic: _rawPrice(prices[PlanPriceKey.resetTraffic]),
  );

  /// Flat columns already scaled by the panel into cents.
  static Plan _fromFlatColumns(
    Map<String, dynamic> json,
    PriceFormat priceFormat,
  ) => _build(
    json,
    monthly: PriceCodec.toCents(json['month_price'], priceFormat),
    quarterly: PriceCodec.toCents(json['quarter_price'], priceFormat),
    halfYearly: PriceCodec.toCents(json['half_year_price'], priceFormat),
    yearly: PriceCodec.toCents(json['year_price'], priceFormat),
    twoYearly: PriceCodec.toCents(json['two_year_price'], priceFormat),
    threeYearly: PriceCodec.toCents(json['three_year_price'], priceFormat),
    onetime: PriceCodec.toCents(json['onetime_price'], priceFormat),
    resetTraffic: PriceCodec.toCents(json['reset_price'], priceFormat),
  );

  static Plan _build(
    Map<String, dynamic> json, {
    required int? monthly,
    required int? quarterly,
    required int? halfYearly,
    required int? yearly,
    required int? twoYearly,
    required int? threeYearly,
    required int? onetime,
    required int? resetTraffic,
  }) => Plan(
    id: JsonRead.integer(json[ResponseKey.resourceId]),
    name: JsonRead.text(json['name']),
    transferEnableGb: JsonRead.integer(json['transfer_enable']),
    show: JsonRead.boolean(json['show']),
    sell: JsonRead.boolean(json['sell'], fallback: true),
    renewalEnabled: JsonRead.boolean(json['renew'], fallback: true),
    resetTrafficMethod: _resetMethod(json['reset_traffic_method']),
    groupId: JsonRead.integerOrNull(json['group_id']),
    tags: JsonRead.stringList(json['tags']),
    content: JsonRead.textOrNull(json['content']),
    speedLimitMbps: JsonRead.integerOrNull(json['speed_limit']),
    deviceLimit: JsonRead.integerOrNull(json['device_limit']),
    capacityLimit: _capacity(json['capacity_limit']),
    sort: JsonRead.integerOrNull(json['sort']),
    monthlyCents: monthly,
    quarterlyCents: quarterly,
    halfYearlyCents: halfYearly,
    yearlyCents: yearly,
    twoYearlyCents: twoYearly,
    threeYearlyCents: threeYearly,
    onetimeCents: onetime,
    resetTrafficCents: resetTraffic,
  );

  /// `prices` values are decimal currency, so multiply by 100.
  static int? _rawPrice(Object? value) =>
      PriceCodec.toCents(value, PriceFormat.decimal);

  static int _resetMethod(Object? value) =>
      JsonRead.integerOrNull(value) ?? ResetTrafficMethod.followSystem;

  /// XBoard substitutes a localised "sold out" string for an exhausted
  /// capacity, so a non-numeric value must map to [PlanCapacity.soldOut]
  /// rather than `null`, which would read as unlimited.
  static int? _capacity(Object? value) {
    if (value == null) {
      return null;
    }
    if (JsonRead.isTextual(value)) {
      return PlanCapacity.soldOut;
    }
    final parsed = JsonRead.integerOrNull(value);
    if (parsed == null) {
      return null;
    }
    return parsed <= 0 ? PlanCapacity.soldOut : parsed;
  }
}
