import '../../../contracts/knowledge_api.dart';
import '../../../core/config/constants/response_keys.dart';
import '../../../core/utils/json_read.dart';
import '../../../models/knowledge_article.dart';
import '../../panel_context.dart';

/// Knowledge base endpoints of V2Board.
///
/// The list endpoint answers `{category: [article, ...]}`; the detail endpoint
/// answers a single article object.
class V2boardKnowledgeApi implements KnowledgeApi {
  const V2boardKnowledgeApi(this._context);

  final PanelContext _context;

  @override
  Future<Map<String, List<KnowledgeArticle>>> getArticles({
    required String language,
    String? keyword,
  }) async {
    final payload = await _context.getPayload(
      _context.paths.knowledgeFetch,
      query: <String, dynamic>{
        RequestKey.language: language,
        if (keyword != null && keyword.isNotEmpty) RequestKey.keyword: keyword,
      },
    );
    final grouped = JsonRead.asMap(payload) ?? const <String, dynamic>{};
    return <String, List<KnowledgeArticle>>{
      for (final entry in grouped.entries)
        entry.key: JsonRead.asMapList(
          entry.value,
        ).map(KnowledgeArticle.fromJson).toList(growable: false),
    };
  }

  @override
  Future<KnowledgeArticle> getArticle(int id) async {
    final payload = await _context.getPayload(
      _context.paths.knowledgeFetch,
      query: <String, dynamic>{RequestKey.resourceId: id},
    );
    return KnowledgeArticle.fromJson(_context.asMap(payload));
  }
}
