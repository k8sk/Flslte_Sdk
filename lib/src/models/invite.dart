import '../core/config/constants/response_keys.dart';
import '../core/utils/json_read.dart';

/// One invite code owned by the current user.
class InviteCode {
  factory InviteCode.fromJson(Map<String, dynamic> json) => InviteCode(
    code: JsonRead.text(json[ResponseKey.code]),
    pv: JsonRead.integer(json['pv']),
    used: JsonRead.boolean(json[ResponseKey.status]),
    createdAt: JsonRead.timestamp(json['created_at']),
  );

  const InviteCode({
    required this.code,
    this.pv = 0,
    this.used = false,
    this.createdAt,
  });

  final String code;

  /// Visit counter reported by the panel.
  final int pv;

  /// `true` once the code has been consumed.
  final bool used;

  final DateTime? createdAt;

  bool get isActive => !used;
}

/// Aggregated invite statistics.
///
/// Both panels answer `stat` as a positional array; the meaning of each index
/// is fixed by the panel API and captured here.
class InviteSummary {
  factory InviteSummary.fromJson(Map<String, dynamic> json) {
    final stat = json['stat'];
    final values = stat is List ? stat : const <Object?>[];
    return InviteSummary(
      codes: JsonRead.asMapList(
        json['codes'],
      ).map(InviteCode.fromJson).toList(growable: false),
      registeredUsers: _at(values, 0),
      confirmedCommissionCents: _at(values, 1),
      pendingCommissionCents: _at(values, 2),
      commissionRate: _at(values, 3),
      availableCommissionCents: _at(values, 4),
    );
  }

  const InviteSummary({
    required this.codes,
    required this.registeredUsers,
    required this.confirmedCommissionCents,
    required this.pendingCommissionCents,
    required this.commissionRate,
    required this.availableCommissionCents,
  });

  final List<InviteCode> codes;
  final int registeredUsers;
  final int confirmedCommissionCents;
  final int pendingCommissionCents;
  final int commissionRate;
  final int availableCommissionCents;

  static int _at(List<Object?> values, int index) =>
      index < values.length ? JsonRead.integer(values[index]) : 0;
}

/// A single commission entry.
class CommissionRecord {
  factory CommissionRecord.fromJson(Map<String, dynamic> json) =>
      CommissionRecord(
        id: JsonRead.integer(json[ResponseKey.resourceId]),
        tradeNo: JsonRead.text(json[ResponseKey.tradeNo]),
        orderAmountCents: JsonRead.integer(json['order_amount']),
        commissionCents: JsonRead.integer(json['get_amount']),
        createdAt: JsonRead.timestamp(json['created_at']),
      );

  const CommissionRecord({
    required this.id,
    required this.tradeNo,
    required this.orderAmountCents,
    required this.commissionCents,
    this.createdAt,
  });

  final int id;
  final String tradeNo;
  final int orderAmountCents;
  final int commissionCents;
  final DateTime? createdAt;
}
