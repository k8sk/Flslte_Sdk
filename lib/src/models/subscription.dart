import '../core/config/constants/price_format.dart';
import '../core/config/constants/response_keys.dart';
import '../core/config/constants/traffic_unit.dart';
import '../core/utils/json_read.dart';
import '../core/utils/traffic_formatter.dart';
import 'plan.dart';

/// Current subscription state for the signed-in user.
class Subscription {
  /// Decodes the subscription payload.
  ///
  /// `plan` is decoded with [priceFormat] because the nested object carries the
  /// same price fields as the plan list on both panels.
  factory Subscription.fromJson(
    Map<String, dynamic> json, {
    required PriceFormat priceFormat,
  }) {
    final planJson = JsonRead.asMap(json['plan']);
    return Subscription(
      uploadBytes: JsonRead.integer(json['u']),
      downloadBytes: JsonRead.integer(json['d']),
      transferEnableBytes: JsonRead.integer(json['transfer_enable']),
      subscribeUrl: JsonRead.text(json['subscribe_url']),
      planId: JsonRead.integerOrNull(json[ResponseKey.planId]),
      email: JsonRead.textOrNull(json['email']),
      subscriptionToken: JsonRead.textOrNull(
        json[ResponseKey.subscriptionToken],
      ),
      expiredAt: JsonRead.timestamp(json['expired_at']),
      nextResetAt: JsonRead.timestamp(json['next_reset_at']),
      deviceLimit: JsonRead.integerOrNull(json['device_limit']),
      speedLimitMbps: JsonRead.integerOrNull(json['speed_limit']),
      resetDaysRemaining: JsonRead.integerOrNull(json['reset_day']),
      onlineDevices: JsonRead.integerOrNull(json['alive_ip']),
      allowNewPeriod: JsonRead.boolean(json['allow_new_period']),
      plan: planJson == null
          ? null
          : Plan.fromJson(planJson, priceFormat: priceFormat),
    );
  }

  const Subscription({
    required this.uploadBytes,
    required this.downloadBytes,
    required this.transferEnableBytes,
    required this.subscribeUrl,
    this.planId,
    this.email,
    this.subscriptionToken,
    this.expiredAt,
    this.nextResetAt,
    this.deviceLimit,
    this.speedLimitMbps,
    this.resetDaysRemaining,
    this.onlineDevices,
    this.allowNewPeriod = false,
    this.plan,
  });

  final int uploadBytes;
  final int downloadBytes;
  final int transferEnableBytes;

  /// Ready-to-use subscription URL built by the panel.
  final String subscribeUrl;

  final int? planId;
  final String? email;

  /// The 32 character subscription secret; never an API credential.
  final String? subscriptionToken;

  /// `null` means the subscription never expires.
  final DateTime? expiredAt;
  final DateTime? nextResetAt;
  final int? deviceLimit;
  final int? speedLimitMbps;

  /// Days until the next traffic reset; `null` when traffic never resets.
  final int? resetDaysRemaining;

  /// V2Board only; `null` on XBoard.
  final int? onlineDevices;

  /// Whether the panel allows renewing the plan once traffic is exhausted.
  ///
  /// Always `false` on XBoard, which has no renewal endpoint. A host should
  /// offer renewal only when this and `capabilities.supportsNewPeriod` agree.
  final bool allowNewPeriod;

  final Plan? plan;

  int get usedBytes => uploadBytes + downloadBytes;

  int get remainingBytes =>
      TrafficFormatter.remaining(total: transferEnableBytes, used: usedBytes);

  double get usageRatio =>
      TrafficFormatter.usageRatio(total: transferEnableBytes, used: usedBytes);

  bool get isExpired {
    final expiry = expiredAt;
    return expiry != null && !expiry.isAfter(DateTime.now());
  }

  bool get hasQuota => remainingBytes > 0;

  double get transferEnableGb => TrafficUnit.toGb(transferEnableBytes);

  bool get isUnlimitedSpeed => speedLimitMbps == null || speedLimitMbps == 0;
}
