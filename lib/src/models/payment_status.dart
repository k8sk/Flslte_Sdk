import '../core/config/constants/business_constants.dart';

/// Payment lifecycle of one order, derived from its `status` code.
enum PaymentStatus {
  /// Gateway has not confirmed the payment yet.
  pending,

  /// Panel is activating the subscription.
  processing,

  /// Payment accepted and order completed.
  paid,

  /// Order was cancelled before payment.
  cancelled,

  /// Order was superseded by a newer one via surplus credit.
  superseded,

  /// Panel reported a status code the SDK does not know.
  unknown;

  bool get isSettled => this == paid || this == cancelled || this == superseded;
}

/// Snapshot returned by `OrderApi.checkPaymentStatus`.
class PaymentStatusResult {
  /// Maps a panel status code onto [PaymentStatus].
  factory PaymentStatusResult.fromOrderStatus(int orderStatus) =>
      PaymentStatusResult(orderStatus: orderStatus, status: _map(orderStatus));

  const PaymentStatusResult({
    required this.orderStatus,
    required this.status,
    this.message,
  });

  /// Raw `status` integer from the panel.
  final int orderStatus;

  final PaymentStatus status;

  /// Optional panel message, populated when the check itself failed softly.
  final String? message;

  bool get isPaid => status == PaymentStatus.paid;

  bool get isPending => status == PaymentStatus.pending;

  bool get isSettled => status.isSettled;

  static PaymentStatus _map(int orderStatus) {
    switch (orderStatus) {
      case OrderStatus.pending:
        return PaymentStatus.pending;
      case OrderStatus.processing:
        return PaymentStatus.processing;
      case OrderStatus.completed:
        return PaymentStatus.paid;
      case OrderStatus.cancelled:
        return PaymentStatus.cancelled;
      case OrderStatus.discounted:
        return PaymentStatus.superseded;
      default:
        return PaymentStatus.unknown;
    }
  }
}
