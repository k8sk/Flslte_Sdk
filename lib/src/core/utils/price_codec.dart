import '../config/constants/price_format.dart';
import 'json_read.dart';

/// Normalises a panel price into integer cents.
///
/// XBoard returns decimal currency amounts, V2Board returns integer cents.
/// Both collapse to cents so that callers never perform unit arithmetic.
abstract final class PriceCodec {
  static int? toCents(Object? value, PriceFormat format) {
    final amount = JsonRead.decimalOrNull(value);
    if (amount == null) {
      return null;
    }
    if (format == PriceFormat.cents) {
      return amount.round();
    }
    return (amount * 100).round();
  }

  /// Converts cents back into the representation expected by [format].
  static num fromCents(int cents, PriceFormat format) {
    if (format == PriceFormat.cents) {
      return cents;
    }
    return cents / 100;
  }

  /// A price is purchasable when it is present and strictly positive.
  static bool isPurchasable(int? cents) => cents != null && cents > 0;
}
