/// Whether a failed request may be sent again.
///
/// Decided per endpoint, never per HTTP method: this SDK has GET endpoints that
/// change state (`resetSecurity`, `inviteSave`, `unbindTelegram`), so a blanket
/// "GET is safe" rule would replay writes.
enum RetrySafety {
  /// Never resend. The caller must verify through a read endpoint instead.
  never,

  /// Resending has no additional effect.
  safe,

  /// Resending is allowed only with an idempotency key the server honours.
  idempotentWithKey;

  /// What an unclassified path is treated as.
  ///
  /// Fail closed: routing a new endpoint through this default is safe because
  /// it simply is not retried, and the classification guard test fails until
  /// the endpoint is given a real value.
  static const RetrySafety unknown = never;

  bool get canRetry => this != RetrySafety.never;
}
