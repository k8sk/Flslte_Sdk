import '../../../contracts/invite_api.dart';
import '../../../core/config/constants/response_keys.dart';
import '../../../core/error/flslte_exception.dart';
import '../../../core/utils/invite_link_builder.dart';
import '../../../core/utils/json_read.dart';
import '../../../models/invite.dart';
import '../../panel_context.dart';

/// Invitation endpoints of V2Board.
class V2boardInviteApi implements InviteApi {
  const V2boardInviteApi({
    required PanelContext context,
    required String baseUrl,
    required String linkTemplate,
  }) : _context = context,
       _baseUrl = baseUrl,
       _linkTemplate = linkTemplate;

  final PanelContext _context;
  final String _baseUrl;
  final String _linkTemplate;

  @override
  Future<InviteSummary> getSummary() async {
    final payload = await _context.getPayload(_context.paths.inviteFetch);
    return InviteSummary.fromJson(_context.asMap(payload));
  }

  @override
  Future<InviteSummary> createCode() async {
    await _context.getPayload(_context.paths.inviteSave);
    return getSummary();
  }

  @override
  Future<List<CommissionRecord>> getCommissionRecords({
    int page = 1,
    int pageSize = 10,
  }) async {
    final payload = await _context.getPayload(
      _context.paths.inviteDetails,
      query: <String, dynamic>{
        RequestKey.current: page,
        RequestKey.pageSize: pageSize,
      },
    );
    return JsonRead.asMapList(
      payload,
    ).map(CommissionRecord.fromJson).toList(growable: false);
  }

  @override
  Future<String> buildInviteLink() async {
    final summary = await getSummary();
    final code = _pickCode(summary.codes);
    if (code == null) {
      throw ApiException(_context.messages.emptyResponse);
    }
    return InviteLinkBuilder.build(
      template: _linkTemplate,
      baseUrl: _baseUrl,
      code: code,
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

  @override
  Future<void> transferToBalance({required int amountCents}) async {
    if (amountCents <= 0) {
      throw ApiException(_context.messages.invalidAmount);
    }
    await _context.postVoid(
      _context.paths.userTransfer,
      body: <String, dynamic>{RequestKey.transferAmount: amountCents},
    );
  }

  String? _pickCode(List<InviteCode> codes) {
    if (codes.isEmpty) {
      return null;
    }
    for (final candidate in codes) {
      if (candidate.isActive) {
        return candidate.code;
      }
    }
    return codes.first.code;
  }
}
