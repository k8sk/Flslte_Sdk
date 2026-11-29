import '../../../contracts/coupon_api.dart';
import '../../../core/config/constants/response_keys.dart';
import '../../../models/coupon.dart';
import '../../panel_context.dart';

/// Coupon validation for V2Board.
class V2boardCouponApi implements CouponApi {
  const V2boardCouponApi(this._context);

  final PanelContext _context;

  @override
  Future<Coupon> check({
    required String code,
    int? planId,
    String? period,
  }) async {
    final payload = await _context.postPayload(
      _context.paths.couponCheck,
      body: <String, dynamic>{
        RequestKey.code: code,
        RequestKey.planId: ?planId,
        if (period != null && period.isNotEmpty) RequestKey.period: period,
      },
    );
    return Coupon.fromJson(_context.asMap(payload));
  }
}
