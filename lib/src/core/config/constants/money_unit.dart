/// Conversion helpers for monetary values.
///
/// Panels store and return money in cents; the SDK keeps `int` cents
/// everywhere and converts only at the presentation boundary.
abstract final class MoneyUnit {
  static const int centsPerUnit = 100;

  static double toDisplay(int cents) => cents / centsPerUnit;

  static int fromDisplay(num displayValue) =>
      (displayValue * centsPerUnit).round();
}
