/// Authentication state broadcast by `TokenManager`.
enum AuthState {
  unauthenticated,
  authenticated;

  bool get isAuthenticated => this == AuthState.authenticated;
}

/// How a panel expects the access token inside the `Authorization` header.
///
/// This is a fixed per-panel decision — never derived from the token content.
enum AuthHeaderStyle {
  /// `Authorization: Bearer <token>` — used by XBoard (Sanctum).
  bearer('Bearer '),

  /// `Authorization: <token>` — used by V2Board (raw JWT).
  raw('');

  const AuthHeaderStyle(this.prefix);

  final String prefix;

  String format(String token) => '$prefix$token';
}
