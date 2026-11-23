import '../models/notice.dart';

/// Announcements published by the panel.
abstract interface class NoticeApi {
  /// Page of announcements, newest first.
  ///
  /// XBoard always serves five items per page and ignores [pageSize].
  Future<List<Notice>> getNotices({int page = 1, int pageSize = 5});
}
