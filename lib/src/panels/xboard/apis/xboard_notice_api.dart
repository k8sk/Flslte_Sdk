import '../../../contracts/notice_api.dart';
import '../../../core/config/constants/response_keys.dart';
import '../../../core/utils/json_read.dart';
import '../../../models/notice.dart';
import '../../panel_context.dart';

/// Announcement endpoints of XBoard.
class XboardNoticeApi implements NoticeApi {
  const XboardNoticeApi(this._context);

  final PanelContext _context;

  /// XBoard serves a fixed page size of five and ignores `pageSize`.
  @override
  Future<List<Notice>> getNotices({int page = 1, int pageSize = 5}) async {
    if (pageSize != _fixedPageSize) {
      _context.logger.info(
        'xboard ignores notice pageSize=$pageSize, serving $_fixedPageSize',
      );
    }
    final payload = await _context.getPayload(
      _context.paths.noticeFetch,
      query: <String, dynamic>{RequestKey.current: page},
    );
    return JsonRead.asMapList(
      payload,
    ).map(Notice.fromJson).toList(growable: false);
  }

  static const int _fixedPageSize = 5;
}
