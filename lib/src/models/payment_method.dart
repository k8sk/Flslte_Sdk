import '../core/config/constants/response_keys.dart';
import '../core/utils/json_read.dart';

/// A payment gateway offered by the panel.
class PaymentMethod {
  factory PaymentMethod.fromJson(Map<String, dynamic> json) => PaymentMethod(
    id: JsonRead.integer(json[ResponseKey.resourceId]),
    name: JsonRead.text(json['name']),
    driver: JsonRead.text(json['payment']),
    icon: JsonRead.textOrNull(json['icon']),
    fixedFeeCents: JsonRead.integerOrNull(json['handling_fee_fixed']),
    percentFee: JsonRead.decimalOrNull(json['handling_fee_percent']),
  );

  const PaymentMethod({
    required this.id,
    required this.name,
    required this.driver,
    this.icon,
    this.fixedFeeCents,
    this.percentFee,
  });

  final int id;
  final String name;

  /// Gateway driver identifier, e.g. `AlipayF2f` on XBoard and `AlipayF2F` on
  /// V2Board. Cache keys and switch statements should stay case sensitive.
  final String driver;

  final String? icon;

  /// Flat surcharge in cents.
  final int? fixedFeeCents;

  /// Percentage surcharge; the panel sends `1.5` for 1.5%.
  final double? percentFee;
}
