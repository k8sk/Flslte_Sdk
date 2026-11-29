import 'package:dio/dio.dart';

import 'constants/app_constants.dart';
import 'constants/http_constants.dart';

/// Transport tuning for the underlying Dio instance.
class HttpConfig {
  const HttpConfig.development({
    this.userAgent = AppConstants.userAgentDev,
    this.proxyUrl,
    this.connectTimeout = HttpConstants.connectTimeout,
    this.receiveTimeout = HttpConstants.receiveTimeout,
    this.sendTimeout = HttpConstants.sendTimeout,
    this.enableAutoDeobfuscation = true,
    this.obfuscationPrefix,
    this.dio,
    this.allowInsecureBaseUrl = true,
  });

  const HttpConfig({
    this.userAgent,
    this.proxyUrl,
    this.connectTimeout = HttpConstants.connectTimeout,
    this.receiveTimeout = HttpConstants.receiveTimeout,
    this.sendTimeout = HttpConstants.sendTimeout,
    this.enableAutoDeobfuscation = true,
    this.obfuscationPrefix,
    this.dio,
    this.allowInsecureBaseUrl = false,
  });

  /// Sent on every request. Defaults to [AppConstants.userAgent].
  final String? userAgent;

  /// Proxy endpoint understood by the injected `ProxyAdapter`.
  final String? proxyUrl;

  final Duration connectTimeout;
  final Duration receiveTimeout;
  final Duration sendTimeout;

  /// Some deployments prefix the JSON body with a marker via a reverse proxy
  /// rewrite rule. When enabled and [obfuscationPrefix] is set, the marker is
  /// stripped before decoding.
  final bool enableAutoDeobfuscation;
  final String? obfuscationPrefix;

  /// Permits a plaintext `http://` base URL.
  ///
  /// Off by default: every request carries an access token, so cleartext
  /// transport exposes the credential. Only set this for a local panel during
  /// development.
  final bool allowInsecureBaseUrl;

  /// Host supplied transport.
  ///
  /// When provided the SDK reuses this instance instead of building its own,
  /// which is how a host routes SDK traffic through the proxy stack it already
  /// owns. The SDK never modifies the instance's `BaseOptions`: the host's
  /// `baseUrl` and response type stay as configured, because the SDK addresses
  /// the panel through absolute URLs built from its own base URL. Timeouts,
  /// `ResponseType.plain` and the JSON content type travel on each request
  /// instead. The SDK's interceptors are installed on the instance but only act
  /// on requests addressed to the panel origin, and are removed again on
  /// `dispose`. `proxyUrl` is ignored in this mode because the host owns the
  /// adapter; `obfuscationPrefix` still applies to panel responses.
  final Dio? dio;

  String get effectiveUserAgent => userAgent ?? AppConstants.userAgent;

  /// True when the SDK builds its own Dio and must attach a proxy.
  bool get usesProxy => dio == null && (proxyUrl?.trim().isNotEmpty ?? false);

  /// True when the host supplied the transport and owns the proxy adapter.
  bool get usesHostDio => dio != null;

  bool get usesDeobfuscation =>
      enableAutoDeobfuscation && (obfuscationPrefix?.isNotEmpty ?? false);

  HttpConfig copyWith({
    String? userAgent,
    String? proxyUrl,
    Duration? connectTimeout,
    Duration? receiveTimeout,
    Duration? sendTimeout,
    bool? enableAutoDeobfuscation,
    String? obfuscationPrefix,
    Dio? dio,
    bool? allowInsecureBaseUrl,
  }) => HttpConfig(
    userAgent: userAgent ?? this.userAgent,
    proxyUrl: proxyUrl ?? this.proxyUrl,
    connectTimeout: connectTimeout ?? this.connectTimeout,
    receiveTimeout: receiveTimeout ?? this.receiveTimeout,
    sendTimeout: sendTimeout ?? this.sendTimeout,
    enableAutoDeobfuscation:
        enableAutoDeobfuscation ?? this.enableAutoDeobfuscation,
    obfuscationPrefix: obfuscationPrefix ?? this.obfuscationPrefix,
    dio: dio ?? this.dio,
    allowInsecureBaseUrl: allowInsecureBaseUrl ?? this.allowInsecureBaseUrl,
  );
}
