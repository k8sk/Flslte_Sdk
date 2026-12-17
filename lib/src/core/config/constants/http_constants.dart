/// Transport-level literals: headers, MIME types, timeouts, schemes and
/// HTTP status codes used by the SDK.
abstract final class HttpConstants {
  static const Duration connectTimeout = Duration(seconds: 30);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const Duration sendTimeout = Duration(seconds: 30);

  /// Per-request limit for remote configuration downloads.
  static const Duration configFetchTimeout = Duration(seconds: 8);

  static const int defaultProxyPort = 1080;
  static const String schemeSocks5 = 'socks5://';
  static const String schemeHttp = 'http://';
  static const String schemeHttps = 'https://';

  static const String headerAuthorization = 'Authorization';
  static const String headerContentType = 'Content-Type';
  static const String headerAccept = 'Accept';
  static const String headerUserAgent = 'User-Agent';
  static const String headerLanguage = 'Content-Language';

  static const String mimeJson = 'application/json';

  static const String bearerPrefix = 'Bearer ';
  static const String noPrefix = '';

  static const int statusOk = 200;
  static const int statusNotModified = 304;
  static const int statusBadRequest = 400;
  static const int statusUnauthorized = 401;
  static const int statusForbidden = 403;
  static const int statusNotFound = 404;
  static const int statusValidationFailed = 422;
  static const int statusTooManyRequests = 429;
  static const int statusServerError = 500;
  static const int statusBadGateway = 502;
  static const int statusServiceUnavailable = 503;
  static const int statusGatewayTimeout = 504;
}
