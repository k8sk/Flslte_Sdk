import '../models/coupon.dart';

/// Coupon validation as a standalone capability.
abstract interface class CouponApi {
  /// Validates [code] for the given plan and optional period.
  ///
  /// Throws `ApiException` when the coupon is unknown, expired, exhausted or
  /// not applicable to the selection.
  Future<Coupon> check({required String code, int? planId, String? period});
}
