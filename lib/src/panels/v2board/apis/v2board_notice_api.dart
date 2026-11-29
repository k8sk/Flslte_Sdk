import '../../../contracts/notice_api.dart';
import '../../../core/config/constants/response_keys.dart';
import '../../../core/utils/json_read.dart';
import '../../../models/notice.dart';
import '../../panel_context.dart';

/// Announcement endpoints of V2Board.
class V2boardNoticeApi implements NoticeApi {
  const V2boardNoticeApi(this._context);

  final PanelContext _context;

  /// V2Board honours a caller supplied page size.
  @override
  Future<List<Notice>> getNotices({int page = 1, int pageSize = 5}) async {
    final payload = await _context.getPayload(
      _context.paths.noticeFetch,
      query: <String, dynamic>{
        RequestKey.current: page,
        RequestKey.noticePageSize: pageSize,
      },
    );
    return JsonRead.asMapList(
      payload,
    ).map(Notice.fromJson).toList(growable: false);
  }
}
