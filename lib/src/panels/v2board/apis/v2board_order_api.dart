import '../../../contracts/order_api.dart';
import '../../../core/config/constants/business_constants.dart';
import '../../../core/config/constants/response_keys.dart';
import '../../../core/error/flslte_exception.dart';
import '../../../core/http/http_request.dart';
import '../../../core/utils/json_read.dart';
import '../../../models/checkout_result.dart';
import '../../../models/coupon.dart';
import '../../../models/order.dart';
import '../../../models/payment_method.dart';
import '../../../models/payment_status.dart';
import '../../panel_context.dart';

/// Order and payment endpoints of V2Board.
///
/// V2Board additionally supports wallet top-ups through `order/save` with
/// `plan_id = 0`, and returns a `refund_amount` column that XBoard renamed to
/// `surplus_credit`.
class V2boardOrderApi implements OrderApi {
  const V2boardOrderApi(this._context);

  final PanelContext _context;

  @override
  Future<List<Order>> getOrders({int? status}) async {
    final payload = await _context.getPayload(
      _context.paths.orderFetch,
      query: status == null
          ? null
          : <String, dynamic>{RequestKey.status: status},
    );
    return JsonRead.asMapList(
      payload,
    ).map(_decodeOrder).toList(growable: false);
  }

  @override
  Future<Order> getOrder(String tradeNo) async {
    final payload = await _context.getPayload(
      _context.paths.orderDetail,
      query: <String, dynamic>{RequestKey.tradeNo: tradeNo},
    );
    return _decodeOrder(_context.asMap(payload));
  }

  @override
  Future<String> createOrder({
    required int planId,
    required String period,
    String? couponCode,
  }) async {
    _requirePurchasablePeriod(period);
    final envelope = await _context.send(
      HttpRequest.post(
        _context.paths.orderSave,
        body: <String, dynamic>{
          RequestKey.planId: planId,
          RequestKey.period: period,
          if (couponCode != null && couponCode.isNotEmpty)
            RequestKey.couponCode: couponCode,
        },
      ),
    );
    return _context.requireText(envelope.data);
  }

  @override
  Future<String> createDepositOrder({required int amountCents}) async {
    if (amountCents <= 0) {
      throw ApiException(_context.messages.invalidAmount);
    }
    final envelope = await _context.send(
      HttpRequest.post(
        _context.paths.orderSave,
        body: <String, dynamic>{
          RequestKey.planId: _depositPlanId,
          RequestKey.period: OrderPeriod.deposit,
          RequestKey.depositAmount: amountCents,
        },
      ),
    );
    return _context.requireText(envelope.data);
  }

  @override
  Future<CheckoutResult> checkout({
    required String tradeNo,
    int? paymentMethodId,
    String? stripeToken,
  }) async {
    final body = await _context.sendRaw(
      HttpRequest.post(
        _context.paths.orderCheckout,
        body: <String, dynamic>{
          RequestKey.tradeNo: tradeNo,
          RequestKey.paymentMethod: ?paymentMethodId,
          if (stripeToken != null && stripeToken.isNotEmpty)
            RequestKey.stripeToken: stripeToken,
        },
      ),
    );
    return _decodeCheckout(body);
  }

  @override
  Future<int> checkStatus(String tradeNo) async {
    final envelope = await _context.send(
      HttpRequest.get(
        _context.paths.orderCheck,
        query: <String, dynamic>{RequestKey.tradeNo: tradeNo},
      ),
    );
    return _context.requireInt(envelope.data);
  }

  @override
  Future<PaymentStatusResult> checkPaymentStatus(String tradeNo) async {
    final status = await checkStatus(tradeNo);
    return PaymentStatusResult.fromOrderStatus(status);
  }

  @override
  Future<void> cancelOrder(String tradeNo) async {
    await _context.postVoid(
      _context.paths.orderCancel,
      body: <String, dynamic>{RequestKey.tradeNo: tradeNo},
    );
  }

  @override
  Future<List<PaymentMethod>> getPaymentMethods() async {
    final payload = await _context.getPayload(
      _context.paths.orderPaymentMethods,
    );
    return JsonRead.asMapList(
      payload,
    ).map(PaymentMethod.fromJson).toList(growable: false);
  }

  @override
  Future<Coupon> checkCoupon({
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

  /// V2Board marks a top-up order with `plan_id = 0`.
  static const int _depositPlanId = 0;

  Order _decodeOrder(Map<String, dynamic> json) =>
      Order.fromJson(json, priceFormat: _context.priceFormat);

  CheckoutResult _decodeCheckout(Object? body) {
    final map = JsonRead.asMap(body);
    if (map == null) {
      throw EnvelopeException(_context.messages.malformedResponse);
    }
    return CheckoutResult(
      type: JsonRead.integer(map[ResponseKey.type]),
      payload: map[ResponseKey.data],
    );
  }

  void _requirePurchasablePeriod(String period) {
    if (period == OrderPeriod.deposit) {
      throw ApiException(_context.messages.validationFailed);
    }
    if (!OrderPeriod.purchasable.contains(period)) {
      throw ApiException(_context.messages.validationFailed);
    }
  }
}
