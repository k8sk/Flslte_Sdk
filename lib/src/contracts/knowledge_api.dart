import '../models/knowledge_article.dart';

/// Knowledge base articles.
abstract interface class KnowledgeApi {
  /// Articles grouped by category.
  ///
  /// [language] is required by both panels; pass the active locale such as
  /// `zh-CN`.
  Future<Map<String, List<KnowledgeArticle>>> getArticles({
    required String language,
    String? keyword,
  });

  /// A single article including its HTML body.
  Future<KnowledgeArticle> getArticle(int id);
}
