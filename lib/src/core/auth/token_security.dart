/// How strongly a [TokenStore] protects the access token at rest.
///
/// Hosts should surface this to the user: a token is a long-lived bearer
/// credential, so [plaintext] storage is only acceptable for low-value
/// accounts.
enum TokenSecurity {
  /// Never written to disk; the session ends with the process.
  memoryOnly,

  /// Written to app-private storage without encryption. Readable by a rooted
  /// device or through a backup extraction.
  plaintext,

  /// Encrypted with a key held by the platform keystore (Android Keystore,
  /// iOS Keychain, Windows DPAPI, libsecret).
  platformKeystore,
}
