import '../core/config/constants/response_keys.dart';
import '../core/utils/json_read.dart';

/// A knowledge base article.
class KnowledgeArticle {
  factory KnowledgeArticle.fromJson(Map<String, dynamic> json) =>
      KnowledgeArticle(
        id: JsonRead.integer(json[ResponseKey.resourceId]),
        category: JsonRead.text(json['category']),
        title: JsonRead.text(json['title']),
        body: JsonRead.textOrNull(json['body']),
        updatedAt: JsonRead.timestamp(json['updated_at']),
      );

  const KnowledgeArticle({
    required this.id,
    required this.category,
    required this.title,
    this.body,
    this.updatedAt,
  });

  final int id;
  final String category;
  final String title;

  /// HTML body; present only for the detail endpoint.
  final String? body;

  final DateTime? updatedAt;
}
