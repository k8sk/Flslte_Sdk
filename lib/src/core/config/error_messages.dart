/// User-facing texts emitted by the SDK.
///
/// Every message can be overridden at initialisation so that hosts can
/// localise or rebrand without patching the package. The default set is
/// Chinese; [SdkErrorMessages.english] is the same set in English, and a host
/// with its own translations should pass its own instance instead.
class SdkErrorMessages {
  const SdkErrorMessages({
    this.notInitialized = 'FlSlteSDK 未初始化，请先调用 initialize()',
    this.emptyBaseUrl = 'baseUrl 不能为空',
    this.unsupportedPanelType = 'panelType 仅支持 xboard 或 v2board',
    this.unsupportedLanguage = '不支持的语言标识',
    this.invalidBaseUrl = 'baseUrl 必须是完整的 http(s) 地址',
    this.insecureBaseUrl = 'baseUrl 必须是 https，访问令牌会明文传输',
    this.emptyResponse = '响应数据为空',
    this.malformedResponse = '响应格式无法解析',
    this.unauthorized = '未登录或登录已过期',
    this.forbidden = '没有访问权限',
    this.notFound = '请求的资源不存在',
    this.validationFailed = '参数校验失败',
    this.tooManyRequests = '请求过于频繁，请稍后重试',
    this.serverError = '服务器异常，请稍后重试',
    this.requestFailed = '请求失败',
    this.networkUnreachable = '网络不可用，请检查网络连接',
    this.requestTimeout = '请求超时，请稍后重试',
    this.requestCancelled = '请求已取消',
    this.certificateRejected = '服务器证书校验未通过',
    this.unknown = '未知错误',
    this.unsupportedOperation = '当前面板不支持该操作',
    this.missingToken = '缺少访问令牌',
    this.invalidAmount = '金额必须大于 0',
    this.emptyAccessToken = '面板未返回访问令牌',
    this.tokenWriteFailed = '访问令牌无法保存',
  });

  /// The same set in English, for a host whose interface is not Chinese.
  const SdkErrorMessages.english()
    : notInitialized = 'FlSlteSDK is not initialised; call initialize() first',
      emptyBaseUrl = 'baseUrl must not be empty',
      unsupportedPanelType = 'panelType must be xboard or v2board',
      unsupportedLanguage = 'Unsupported language tag',
      invalidBaseUrl = 'baseUrl must be a full http(s) URL',
      insecureBaseUrl =
          'baseUrl must be https; access tokens would travel '
          'in the clear',
      emptyResponse = 'The panel returned no data',
      malformedResponse = 'The panel response could not be parsed',
      unauthorized = 'Not signed in, or the session expired',
      forbidden = 'Access denied',
      notFound = 'The requested resource does not exist',
      validationFailed = 'Some fields were rejected',
      tooManyRequests = 'Too many requests; try again later',
      serverError = 'The panel failed to handle the request',
      requestFailed = 'The request failed',
      networkUnreachable = 'No network connection',
      requestTimeout = 'The request timed out; try again later',
      requestCancelled = 'The request was cancelled',
      certificateRejected = 'The server certificate was rejected',
      unknown = 'Unknown error',
      unsupportedOperation = 'The active panel does not support this action',
      missingToken = 'No access token is available',
      invalidAmount = 'The amount must be greater than zero',
      emptyAccessToken = 'The panel returned no access token',
      tokenWriteFailed = 'The access token could not be saved';

  final String notInitialized;
  final String emptyBaseUrl;
  final String unsupportedPanelType;
  final String unsupportedLanguage;
  final String invalidBaseUrl;
  final String insecureBaseUrl;
  final String emptyResponse;
  final String malformedResponse;
  final String unauthorized;
  final String forbidden;
  final String notFound;
  final String validationFailed;
  final String tooManyRequests;
  final String serverError;
  final String requestFailed;
  final String networkUnreachable;
  final String requestTimeout;
  final String requestCancelled;
  final String certificateRejected;
  final String unknown;
  final String unsupportedOperation;
  final String missingToken;
  final String invalidAmount;
  final String emptyAccessToken;
  final String tokenWriteFailed;

  SdkErrorMessages copyWith({
    String? notInitialized,
    String? emptyBaseUrl,
    String? unsupportedPanelType,
    String? unsupportedLanguage,
    String? invalidBaseUrl,
    String? insecureBaseUrl,
    String? emptyResponse,
    String? malformedResponse,
    String? unauthorized,
    String? forbidden,
    String? notFound,
    String? validationFailed,
    String? tooManyRequests,
    String? serverError,
    String? requestFailed,
    String? networkUnreachable,
    String? requestTimeout,
    String? requestCancelled,
    String? certificateRejected,
    String? unknown,
    String? unsupportedOperation,
    String? missingToken,
    String? invalidAmount,
    String? emptyAccessToken,
    String? tokenWriteFailed,
  }) => SdkErrorMessages(
    notInitialized: notInitialized ?? this.notInitialized,
    emptyBaseUrl: emptyBaseUrl ?? this.emptyBaseUrl,
    unsupportedPanelType: unsupportedPanelType ?? this.unsupportedPanelType,
    unsupportedLanguage: unsupportedLanguage ?? this.unsupportedLanguage,
    invalidBaseUrl: invalidBaseUrl ?? this.invalidBaseUrl,
    insecureBaseUrl: insecureBaseUrl ?? this.insecureBaseUrl,
    emptyResponse: emptyResponse ?? this.emptyResponse,
    malformedResponse: malformedResponse ?? this.malformedResponse,
    unauthorized: unauthorized ?? this.unauthorized,
    forbidden: forbidden ?? this.forbidden,
    notFound: notFound ?? this.notFound,
    validationFailed: validationFailed ?? this.validationFailed,
    tooManyRequests: tooManyRequests ?? this.tooManyRequests,
    serverError: serverError ?? this.serverError,
    requestFailed: requestFailed ?? this.requestFailed,
    networkUnreachable: networkUnreachable ?? this.networkUnreachable,
    requestTimeout: requestTimeout ?? this.requestTimeout,
    requestCancelled: requestCancelled ?? this.requestCancelled,
    certificateRejected: certificateRejected ?? this.certificateRejected,
    unknown: unknown ?? this.unknown,
    unsupportedOperation: unsupportedOperation ?? this.unsupportedOperation,
    missingToken: missingToken ?? this.missingToken,
    invalidAmount: invalidAmount ?? this.invalidAmount,
    emptyAccessToken: emptyAccessToken ?? this.emptyAccessToken,
    tokenWriteFailed: tokenWriteFailed ?? this.tokenWriteFailed,
  );
}
