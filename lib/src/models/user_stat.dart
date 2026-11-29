import '../core/config/constants/response_keys.dart';
import '../core/utils/json_read.dart';

/// Counters rendered on the dashboard badge row.
class UserStat {
  /// Decodes the positional array returned by `/user/getStat`.
  factory UserStat.fromJson(Object? json) {
    final values = json is List ? json : const <Object?>[];
    return UserStat(
      pendingOrders: _at(values, _pendingIndex),
      openTickets: _at(values, _openTicketIndex),
      invitedUsers: _at(values, _invitedIndex),
    );
  }

  const UserStat({
    required this.pendingOrders,
    required this.openTickets,
    required this.invitedUsers,
  });

  final int pendingOrders;
  final int openTickets;
  final int invitedUsers;

  static const int _pendingIndex = 0;
  static const int _openTicketIndex = 1;
  static const int _invitedIndex = 2;

  static int _at(List<Object?> values, int index) =>
      index < values.length ? JsonRead.integer(values[index]) : 0;
}

/// One session entry returned by `/user/getActiveSession`.
class UserSession {
  factory UserSession.fromJson(Map<String, dynamic> json) => UserSession(
    id: JsonRead.text(
      json[ResponseKey.resourceId] ?? json[ResponseKey.sessionId],
    ),
    name: JsonRead.text(json['name']),
    lastUsedAt: JsonRead.timestamp(json['last_used_at']),
    expiresAt: JsonRead.timestamp(json['expires_at']),
    createdAt: JsonRead.timestamp(json['created_at']),
  );

  const UserSession({
    required this.id,
    required this.name,
    this.lastUsedAt,
    this.expiresAt,
    this.createdAt,
  });

  /// Sanctum token id on XBoard, or the session GUID on V2Board.
  final String id;

  /// Device label stored with the token.
  final String name;

  final DateTime? lastUsedAt;
  final DateTime? expiresAt;
  final DateTime? createdAt;
}
