import '../auth/auth_failure_policy.dart';
import '../auth/token_security.dart';
import '../auth/token_store.dart';
import '../error/flslte_exception.dart';
import 'constants/app_constants.dart';
import 'error_messages.dart';
import 'http_config.dart';
import 'log_config.dart';

/// Where the access token is persisted.
enum TokenStorageMode { persistent, memory }

/// Immutable initialisation payload for `FlslteSDK`.
class SdkConfig {
  const SdkConfig({
    required this.baseUrl,
    required this.panelType,
    this.httpConfig = const HttpConfig(),
    this.logConfig = const LogConfig(),
    this.messages = const SdkErrorMessages(),
    this.storageMode = TokenStorageMode.persistent,
    this.language = AppConstants.defaultLanguage,
    this.tokenStore,
    this.authFailurePolicy = AuthFailurePolicy.keepToken,
  });

  final String baseUrl;

  /// Either `xboard` or `v2board` (case insensitive).
  final String panelType;

  final HttpConfig httpConfig;
  final LogConfig logConfig;
  final SdkErrorMessages messages;

  /// Ignored when [tokenStore] is supplied.
  final TokenStorageMode storageMode;

  /// Sent as `Content-Language`; must be one of
  /// [AppConstants.supportedLanguages].
  final String? language;

  /// Host supplied token persistence.
  ///
  /// A production host injects a keystore-backed implementation here so the
  /// token is encrypted at rest. When absent the SDK falls back to
  /// [PrefsTokenStore], which stores plaintext.
  final TokenStore? tokenStore;

  /// Applied when the panel rejects the token with `401`/`403`.
  final AuthFailurePolicy authFailurePolicy;

  /// `baseUrl` without a trailing slash.
  String get normalizedBaseUrl {
    final trimmed = baseUrl.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  /// Effective language header value, falling back to the default.
  String get effectiveLanguage => language ?? AppConstants.defaultLanguage;

  /// Throws [ConfigException] when the payload cannot be used.
  ///
  /// A plaintext `http://` base URL is only tolerated when
  /// [HttpConfig.allowInsecureBaseUrl] is set, because every request carries a
  /// bearer token that would otherwise travel in the clear.
  SdkConfig validate() {
    if (baseUrl.trim().isEmpty) {
      throw ConfigException(messages.emptyBaseUrl);
    }
    if (!AppConstants.supportedLanguages.contains(effectiveLanguage)) {
      throw ConfigException(messages.unsupportedLanguage);
    }
    _validateScheme();
    return this;
  }

  void _validateScheme() {
    final uri = Uri.tryParse(normalizedBaseUrl);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw ConfigException(messages.invalidBaseUrl);
    }
    final isHttps = uri.scheme == AppConstants.schemeHttps;
    if (!isHttps && !httpConfig.allowInsecureBaseUrl) {
      throw ConfigException(messages.insecureBaseUrl);
    }
  }

  /// Protection level the resolved store will provide.
  TokenSecurity get effectiveTokenSecurity =>
      tokenStore?.security ??
      (storageMode == TokenStorageMode.memory
          ? TokenSecurity.memoryOnly
          : TokenSecurity.plaintext);

  SdkConfig copyWith({
    String? baseUrl,
    String? panelType,
    HttpConfig? httpConfig,
    LogConfig? logConfig,
    SdkErrorMessages? messages,
    TokenStorageMode? storageMode,
    String? language,
    TokenStore? tokenStore,
    AuthFailurePolicy? authFailurePolicy,
  }) => SdkConfig(
    baseUrl: baseUrl ?? this.baseUrl,
    panelType: panelType ?? this.panelType,
    httpConfig: httpConfig ?? this.httpConfig,
    logConfig: logConfig ?? this.logConfig,
    messages: messages ?? this.messages,
    storageMode: storageMode ?? this.storageMode,
    language: language ?? this.language,
    tokenStore: tokenStore ?? this.tokenStore,
    authFailurePolicy: authFailurePolicy ?? this.authFailurePolicy,
  );
}
