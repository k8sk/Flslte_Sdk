import '../core/config/constants/response_keys.dart';
import '../core/utils/json_read.dart';

/// An announcement published by the panel.
class Notice {
  factory Notice.fromJson(Map<String, dynamic> json) => Notice(
    id: JsonRead.integer(json[ResponseKey.resourceId]),
    title: JsonRead.text(json['title']),
    content: JsonRead.text(json['content']),
    imageUrl: JsonRead.textOrNull(json['img_url']),
    tags: JsonRead.stringList(json['tags']),
    createdAt: JsonRead.timestamp(json['created_at']),
  );

  const Notice({
    required this.id,
    required this.title,
    required this.content,
    this.imageUrl,
    this.tags = const <String>[],
    this.createdAt,
  });

  final int id;
  final String title;

  /// HTML body; the host is responsible for sanitising before rendering.
  final String content;

  final String? imageUrl;
  final List<String> tags;
  final DateTime? createdAt;
}
