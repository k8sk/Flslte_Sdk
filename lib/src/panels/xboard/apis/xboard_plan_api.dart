import '../../../contracts/plan_api.dart';
import '../../../core/config/constants/response_keys.dart';
import '../../../core/utils/json_read.dart';
import '../../../models/plan.dart';
import '../../panel_context.dart';

/// Plan catalogue of XBoard.
class XboardPlanApi implements PlanApi {
  const XboardPlanApi(this._context);

  final PanelContext _context;

  @override
  Future<List<Plan>> getPlans() async {
    final payload = await _context.getPayload(_context.paths.planFetch);
    return JsonRead.asMapList(payload).map(_decode).toList(growable: false);
  }

  @override
  Future<Plan?> getPlan(int id) async {
    final payload = await _context.getPayload(
      _context.paths.planFetch,
      query: <String, dynamic>{RequestKey.resourceId: id},
    );
    final json = JsonRead.asMap(payload);
    return json == null ? null : _decode(json);
  }

  Plan _decode(Map<String, dynamic> json) =>
      Plan.fromJson(json, priceFormat: _context.priceFormat);
}
