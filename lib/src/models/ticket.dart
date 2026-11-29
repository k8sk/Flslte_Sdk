import '../core/config/constants/business_constants.dart';
import '../core/config/constants/response_keys.dart';
import '../core/utils/json_read.dart';

/// A support ticket without its conversation.
class Ticket {
  factory Ticket.fromJson(Map<String, dynamic> json) => Ticket(
    id: JsonRead.integer(json[ResponseKey.resourceId]),
    subject: JsonRead.text(json[ResponseKey.subject]),
    level: JsonRead.integer(json[ResponseKey.level]),
    status: JsonRead.integer(json[ResponseKey.status]),
    replyStatus: JsonRead.integer(json['reply_status']),
    createdAt: JsonRead.timestamp(json['created_at']),
    updatedAt: JsonRead.timestamp(json['updated_at']),
  );

  const Ticket({
    required this.id,
    required this.subject,
    required this.level,
    required this.status,
    required this.replyStatus,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final String subject;

  /// One of `TicketLevel`.
  final int level;

  /// `TicketStatus.opening` or `TicketStatus.closed`.
  final int status;

  /// `0` when the staff answer is pending, `1` once answered.
  final int replyStatus;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isClosed => status == TicketStatus.closed;

  bool get awaitsReply => replyStatus == TicketReplyStatus.awaitingStaff;
}

/// One message inside a ticket thread.
class TicketMessage {
  factory TicketMessage.fromJson(Map<String, dynamic> json) => TicketMessage(
    id: JsonRead.integer(json[ResponseKey.resourceId]),
    body: JsonRead.text(json[ResponseKey.message]),
    isMine: JsonRead.boolean(json['is_me']),
    createdAt: JsonRead.timestamp(json['created_at']),
  );

  const TicketMessage({
    required this.id,
    required this.body,
    required this.isMine,
    this.createdAt,
  });

  final int id;
  final String body;

  /// `true` when the current user wrote the message.
  final bool isMine;

  final DateTime? createdAt;
}

/// A ticket together with its ordered messages.
class TicketDetail {
  factory TicketDetail.fromJson(Map<String, dynamic> json) => TicketDetail(
    ticket: Ticket.fromJson(json),
    messages: JsonRead.asMapList(
      json['message'],
    ).map(TicketMessage.fromJson).toList(growable: false),
  );

  const TicketDetail({required this.ticket, required this.messages});

  final Ticket ticket;
  final List<TicketMessage> messages;
}
