import '../config/constants/app_constants.dart';

/// Scheme, host and port of a panel address, compared strictly.
///
/// The SDK used to decide whether a request belonged to the panel with
/// `uri.toString().startsWith(origin)`. That treats `panel.example.evil.com`
/// and `panel.example:8443` as the same origin as `panel.example`, so a token
/// could be attached to an attacker-controlled host. Comparing the parsed
/// triple removes the prefix confusion entirely.
class EndpointOrigin {
  const EndpointOrigin._(this.scheme, this.host, this.port);

  final String scheme;

  /// Lower-cased, because host names are case insensitive.
  final String host;

  /// Effective port, so `https://h` and `https://h:443` are the same origin.
  final int port;

  /// Whether this origin is protected in transit.
  bool get isSecure => scheme == AppConstants.schemeHttps;

  /// Parses [raw], returning `null` unless it is an absolute http(s) URL.
  static EndpointOrigin? parse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    return uri == null ? null : of(uri);
  }

  /// Origin of an already parsed [uri], or `null` for a non-http(s) scheme.
  static EndpointOrigin? of(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != AppConstants.schemeHttps &&
        scheme != AppConstants.schemeHttp) {
      return null;
    }
    if (uri.host.isEmpty) {
      return null;
    }
    return EndpointOrigin._(scheme, uri.host.toLowerCase(), uri.port);
  }

  /// True when [uri] resolves to exactly this scheme, host and port.
  bool matches(Uri uri) {
    final other = of(uri);
    return other != null && this == other;
  }

  @override
  bool operator ==(Object other) =>
      other is EndpointOrigin &&
      other.scheme == scheme &&
      other.host == host &&
      other.port == port;

  @override
  int get hashCode => Object.hash(scheme, host, port);

  @override
  String toString() => '$scheme://$host:$port';
}
