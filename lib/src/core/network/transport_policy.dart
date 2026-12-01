import 'endpoint_origin.dart';

/// Whether cleartext HTTP may be used.
///
/// The SDK sends a long-lived bearer token on every panel request, so plaintext
/// transport exposes a credential. HTTPS is therefore the only default.
///
/// The policy is supplied by the host at build time and is deliberately **not**
/// readable from remote configuration: a `panels.json` that could loosen it
/// would let whoever controls the config file downgrade every client to HTTP.
class TransportPolicy {
  /// Production default: HTTPS only.
  const TransportPolicy() : allowInsecureHttp = false;

  /// Opt-in for a local panel during development.
  const TransportPolicy.development() : allowInsecureHttp = true;

  /// Escape hatch for a host that already enforced a policy before constructing
  /// this one, such as the legacy `HttpConfig.allowInsecureBaseUrl` flag.
  const TransportPolicy.withInsecureHttp({required bool allowed})
    : allowInsecureHttp = allowed;

  final bool allowInsecureHttp;

  /// Whether [origin] may receive requests under this policy.
  bool permits(EndpointOrigin origin) => origin.isSecure || allowInsecureHttp;

  /// Whether [uri] may be requested under this policy.
  ///
  /// A non-http(s) scheme is never permitted, whatever the policy.
  bool permitsUri(Uri uri) {
    final origin = EndpointOrigin.of(uri);
    return origin != null && permits(origin);
  }

  /// Whether a redirect chain that started at [from] and landed on [to]
  /// is a downgrade this policy forbids.
  ///
  /// A hop from HTTPS to HTTP would expose the token after the first request
  /// succeeded, and redirects are attacker-influenced by nature.
  static bool isDowngrade(Uri from, Uri to) =>
      from.scheme == 'https' && to.scheme == 'http';
}
