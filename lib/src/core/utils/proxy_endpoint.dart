import '../config/constants/http_constants.dart';

/// Splits a proxy string into the parts accepted by a `ProxyAdapter`.
///
/// Accepted inputs:
/// - `socks5://user:pass@host:port`
/// - `socks5://host:port`
/// - `http://host:port`
/// - `host:port`
class ProxyEndpoint {
  const ProxyEndpoint({
    required this.host,
    required this.port,
    this.username,
    this.password,
  });

  final String host;
  final int port;
  final String? username;
  final String? password;

  bool get hasCredentials => username != null && password != null;

  /// Redacted description safe for logs.
  ///
  /// Credentials are never included so a proxy password cannot leak through a
  /// log line or a crash report.
  @override
  String toString() =>
      'ProxyEndpoint($host:$port${hasCredentials ? ', auth' : ''})';

  /// Parses [raw]; returns `null` when the value is not usable.
  static ProxyEndpoint? parse(String? raw) {
    final input = raw?.trim();
    if (input == null || input.isEmpty) {
      return null;
    }
    final withoutScheme = _stripScheme(input);
    final parts = _splitCredentials(withoutScheme);
    final hostAndPort = parts.hostAndPort.split(':');
    final host = hostAndPort.first;
    if (host.isEmpty) {
      return null;
    }
    final port = hostAndPort.length > 1
        ? int.tryParse(hostAndPort[1]) ?? HttpConstants.defaultProxyPort
        : HttpConstants.defaultProxyPort;
    return ProxyEndpoint(
      host: host,
      port: port,
      username: parts.username,
      password: parts.password,
    );
  }

  static String _stripScheme(String input) {
    final lower = input.toLowerCase();
    if (lower.startsWith(HttpConstants.schemeSocks5)) {
      return input.substring(HttpConstants.schemeSocks5.length);
    }
    if (lower.startsWith(HttpConstants.schemeHttps)) {
      return input.substring(HttpConstants.schemeHttps.length);
    }
    if (lower.startsWith(HttpConstants.schemeHttp)) {
      return input.substring(HttpConstants.schemeHttp.length);
    }
    return input;
  }

  static _CredentialSplit _splitCredentials(String input) {
    final atIndex = input.lastIndexOf('@');
    if (atIndex < 0) {
      return _CredentialSplit(hostAndPort: input);
    }
    final credentials = input.substring(0, atIndex);
    final hostAndPort = input.substring(atIndex + 1);
    final colonIndex = credentials.indexOf(':');
    if (colonIndex < 0) {
      return _CredentialSplit(hostAndPort: hostAndPort);
    }
    return _CredentialSplit(
      hostAndPort: hostAndPort,
      username: credentials.substring(0, colonIndex),
      password: credentials.substring(colonIndex + 1),
    );
  }
}

class _CredentialSplit {
  const _CredentialSplit({
    required this.hostAndPort,
    this.username,
    this.password,
  });

  final String hostAndPort;
  final String? username;
  final String? password;
}
