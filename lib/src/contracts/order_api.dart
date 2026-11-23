import '../models/checkout_result.dart';
import '../models/coupon.dart';
import '../models/order.dart';
import '../models/payment_method.dart';
import '../models/payment_status.dart';

/// Orders, coupons and their payment flow.
abstract interface class OrderApi {
  /// Orders of the current user, newest first.
  Future<List<Order>> getOrders({int? status});

  /// One order by trade number.
  ///
  /// Throws `ApiException` when the order does not belong to the user.
  Future<Order> getOrder(String tradeNo);

  /// Creates a plan order and returns the trade number.
  ///
  /// [period] must be one of `OrderPeriod.purchasable`.
  Future<String> createOrder({
    required int planId,
    required String period,
    String? couponCode,
  });

  /// Creates a wallet top-up order and returns the trade number.
  ///
  /// V2Board only. Throws `UnsupportedOperationException` on XBoard.
  Future<String> createDepositOrder({required int amountCents});

  /// Asks the panel to start the payment for [tradeNo] on [paymentMethodId].
  ///
  /// [stripeToken] is forwarded verbatim and is only meaningful for the Stripe
  /// drivers.
  Future<CheckoutResult> checkout({
    required String tradeNo,
    int? paymentMethodId,
    String? stripeToken,
  });

  /// Current status of [tradeNo]; compare against `OrderStatus`.
  Future<int> checkStatus(String tradeNo);

  /// Same lookup as [checkStatus], classified into [PaymentStatusResult].
  ///
  /// Convenience for polling loops: stop when `result.isSettled`.
  Future<PaymentStatusResult> checkPaymentStatus(String tradeNo);

  Future<void> cancelOrder(String tradeNo);

  Future<List<PaymentMethod>> getPaymentMethods();

  /// Validates a coupon for the given plan and optional period.
  Future<Coupon> checkCoupon({
    required String code,
    int? planId,
    String? period,
  });
}
