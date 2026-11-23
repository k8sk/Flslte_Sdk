/// Package-level identity, header values and language settings.
abstract final class AppConstants {
  static const String packageName = 'flslte_sdk';
  static const String logTag = 'FlSlteSDK';

  static const String userAgent = 'FlSlteSDK/1.0';
  static const String userAgentDev = 'FlSlteSDK/1.0-dev';

  static const String languageHeader = 'Content-Language';
  static const String defaultLanguage = 'zh-CN';

  static const List<String> supportedLanguages = <String>[
    'zh-CN',
    'zh-TW',
    'en-US',
    'ja-JP',
    'vi-VN',
    'ko-KR',
    'fa-IR',
  ];

  static const String exceptionPrefix = 'FlSlteException';

  /// Transport schemes recognised when validating `baseUrl`.
  static const String schemeHttps = 'https';
  static const String schemeHttp = 'http';
}
