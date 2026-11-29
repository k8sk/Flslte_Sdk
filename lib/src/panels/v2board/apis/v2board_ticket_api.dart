import '../../../contracts/ticket_api.dart';
import '../../../core/config/constants/business_constants.dart';
import '../../../core/config/constants/response_keys.dart';
import '../../../core/error/flslte_exception.dart';
import '../../../core/utils/json_read.dart';
import '../../../models/ticket.dart';
import '../../panel_context.dart';

/// Support ticket endpoints of V2Board.
class V2boardTicketApi implements TicketApi {
  const V2boardTicketApi(this._context);

  final PanelContext _context;

  @override
  Future<List<Ticket>> getTickets() async {
    final payload = await _context.getPayload(_context.paths.ticketFetch);
    return JsonRead.asMapList(
      payload,
    ).map(Ticket.fromJson).toList(growable: false);
  }

  @override
  Future<TicketDetail> getTicket(int id) async {
    final payload = await _context.getPayload(
      _context.paths.ticketFetch,
      query: <String, dynamic>{RequestKey.resourceId: id},
    );
    return TicketDetail.fromJson(_context.asMap(payload));
  }

  @override
  Future<void> createTicket({
    required String subject,
    required String message,
    required int level,
  }) async {
    if (!TicketLevel.isValid(level)) {
      throw ApiException(_context.messages.validationFailed);
    }
    await _context.postVoid(
      _context.paths.ticketSave,
      body: <String, dynamic>{
        RequestKey.subject: subject,
        RequestKey.message: message,
        RequestKey.level: level,
      },
    );
  }

  @override
  Future<void> replyTicket({required int id, required String message}) async {
    await _context.postVoid(
      _context.paths.ticketReply,
      body: <String, dynamic>{
        RequestKey.resourceId: id,
        RequestKey.message: message,
      },
    );
  }

  @override
  Future<void> closeTicket(int id) async {
    await _context.postVoid(
      _context.paths.ticketClose,
      body: <String, dynamic>{RequestKey.resourceId: id},
    );
  }

  @override
  Future<void> requestWithdrawal({
    required String method,
    required String account,
  }) async {
    await _context.postVoid(
      _context.paths.ticketWithdraw,
      body: <String, dynamic>{
        RequestKey.withdrawMethod: method,
        RequestKey.withdrawAccount: account,
      },
    );
  }
}
