import '../core/config/constants/business_constants.dart';

/// Instruction returned by the checkout endpoint.
///
/// The host must react according to [type]:
/// - [CheckoutType.free] — already paid, refresh the subscription
/// - [CheckoutType.qrCode] — render [payload] as a QR code
/// - [CheckoutType.redirect] — open [payload] as a URL
/// - [CheckoutType.synchronousPaid] — paid in-band, refresh the subscription
class CheckoutResult {
  const CheckoutResult({required this.type, this.payload});

  final int type;

  /// `String` for QR/redirect, `bool` or `null` otherwise.
  final Object? payload;

  bool get isFree => type == CheckoutType.free;

  bool get isSynchronousPaid => type == CheckoutType.synchronousPaid;

  bool get isQrCode => type == CheckoutType.qrCode;

  bool get isRedirect => type == CheckoutType.redirect;

  /// Redirect or QR target, or `null` when the panel sent no string.
  String? get target => payload is String ? payload! as String : null;

  /// True when the order needs no further gateway interaction.
  bool get isSettled => isFree || isSynchronousPaid;
}
