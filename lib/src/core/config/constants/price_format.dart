/// Unit used by a panel when it serialises plan prices.
enum PriceFormat {
  /// Price already expressed in cents. Both panels report this way: XBoard's
  /// plan resource multiplies the stored decimal price by 100, and V2Board
  /// stores cents natively.
  cents,

  /// Price as a decimal currency amount. Reserved for panels that expose yuan
  /// directly.
  decimal,
}
