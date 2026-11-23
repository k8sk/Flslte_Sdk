import '../core/config/constants/response_keys.dart';
import '../core/utils/json_read.dart';

/// Account snapshot returned by `/user/info`.
///
/// Money fields are cents, traffic counters are bytes.
class UserInfo {
  factory UserInfo.fromJson(Map<String, dynamic> json) => UserInfo(
    email: JsonRead.text(json['email']),
    transferEnable: JsonRead.integer(json['transfer_enable']),
    banned: JsonRead.boolean(json['banned']),
    remindExpire: JsonRead.boolean(
      json[ResponseKey.remindExpire],
      fallback: true,
    ),
    remindTraffic: JsonRead.boolean(
      json[ResponseKey.remindTraffic],
      fallback: true,
    ),
    balanceCents: JsonRead.integer(json['balance']),
    commissionBalanceCents: JsonRead.integer(json['commission_balance']),
    uuid: JsonRead.text(json['uuid']),
    avatarUrl: JsonRead.text(json['avatar_url']),
    lastLoginAt: JsonRead.timestamp(json['last_login_at']),
    createdAt: JsonRead.timestamp(json['created_at']),
    expiredAt: JsonRead.timestamp(json['expired_at']),
    planId: JsonRead.integerOrNull(json[ResponseKey.planId]),
    discountPercent: JsonRead.integerOrNull(json['discount']),
    commissionRate: JsonRead.decimalOrNull(json['commission_rate']),
    telegramId: JsonRead.textOrNull(json['telegram_id']),
    autoRenewal: JsonRead.boolean(json[ResponseKey.autoRenewal]),
  );

  const UserInfo({
    required this.email,
    required this.transferEnable,
    required this.banned,
    required this.remindExpire,
    required this.remindTraffic,
    required this.balanceCents,
    required this.commissionBalanceCents,
    required this.uuid,
    required this.avatarUrl,
    this.lastLoginAt,
    this.createdAt,
    this.expiredAt,
    this.planId,
    this.discountPercent,
    this.commissionRate,
    this.telegramId,
    this.autoRenewal = false,
  });

  final String email;
  final int transferEnable;
  final bool banned;
  final bool remindExpire;
  final bool remindTraffic;
  final int balanceCents;
  final int commissionBalanceCents;
  final String uuid;
  final String avatarUrl;
  final DateTime? lastLoginAt;
  final DateTime? createdAt;

  /// `null` means the subscription never expires.
  final DateTime? expiredAt;
  final int? planId;
  final int? discountPercent;
  final double? commissionRate;
  final String? telegramId;

  /// V2Board only; always `false` on XBoard.
  final bool autoRenewal;

  bool get isBanned => banned;

  bool get hasExpiry => expiredAt != null;
}
