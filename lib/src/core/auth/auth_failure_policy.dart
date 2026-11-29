/// What the SDK does with the stored token when the panel rejects it with a
/// `401` or `403`.
///
/// The policy is chosen at initialisation through
/// `FlslteSDK.initialize(authFailurePolicy:)`.
enum AuthFailurePolicy {
  /// Keeps the stored token and only raises `AuthException`; the host decides
  /// whether to sign the user out. The default, because a rejected request can
  /// also mean a captive portal or a panel hiccup the host wants to retry.
  keepToken,

  /// Clears the stored token and broadcasts `AuthState.unauthenticated`
  /// before the `AuthException` reaches the caller. For hosts whose login
  /// screen is the only sensible destination after a rejected token.
  clearToken,
}
