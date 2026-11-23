import '../models/ticket.dart';

/// Support tickets and commission withdrawal requests.
abstract interface class TicketApi {
  /// All tickets of the current user, newest first.
  Future<List<Ticket>> getTickets();

  /// One ticket with its message thread.
  Future<TicketDetail> getTicket(int id);

  /// Opens a ticket. [level] must be one of `TicketLevel`.
  ///
  /// Panels allow a single open ticket per user; the second attempt fails with
  /// `ApiException`.
  Future<void> createTicket({
    required String subject,
    required String message,
    required int level,
  });

  Future<void> replyTicket({required int id, required String message});

  Future<void> closeTicket(int id);

  /// Opens a withdrawal request ticket.
  Future<void> requestWithdrawal({
    required String method,
    required String account,
  });
}
