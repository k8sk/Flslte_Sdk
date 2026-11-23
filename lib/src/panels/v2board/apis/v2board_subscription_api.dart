import '../../../contracts/subscription_api.dart';
import '../../../core/error/flslte_exception.dart';
import '../../../core/utils/json_read.dart';
import '../../../models/subscription.dart';
import '../../../models/traffic_record.dart';
import '../../panel_context.dart';

/// Subscription endpoints of V2Board.
class V2boardSubscriptionApi implements SubscriptionApi {
  const V2boardSubscriptionApi(this._context);

  final PanelContext _context;

  @override
  Future<Subscription> getSubscription() async {
    final payload = await _context.getPayload(_context.paths.userSubscribe);
    return Subscription.fromJson(
      _context.asMap(payload),
      priceFormat: _context.priceFormat,
    );
  }

  @override
  Future<String> getSubscribeUrl() async {
    final subscription = await getSubscription();
    if (subscription.subscribeUrl.isEmpty) {
      throw ApiException(_context.messages.emptyResponse);
    }
    return subscription.subscribeUrl;
  }

  @override
  Future<List<TrafficRecord>> getTrafficLog() async {
    final payload = await _context.getPayload(_context.paths.trafficLog);
    return JsonRead.asMapList(
      payload,
    ).map(TrafficRecord.fromJson).toList(growable: false);
  }

  @override
  Future<void> requestNewPeriod() async {
    final path = _context.paths.userNewPeriod;
    if (path == null) {
      throw UnsupportedOperationException(
        _context.messages.unsupportedOperation,
      );
    }
    await _context.postVoid(path);
  }
}
