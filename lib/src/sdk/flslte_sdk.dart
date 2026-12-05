import '../contracts/app_config_api.dart';
import '../contracts/auth_api.dart';
import '../contracts/coupon_api.dart';
import '../contracts/invite_api.dart';
import '../contracts/knowledge_api.dart';
import '../contracts/notice_api.dart';
import '../contracts/order_api.dart';
import '../contracts/plan_api.dart';
import '../contracts/subscription_api.dart';
import '../contracts/ticket_api.dart';
import '../contracts/user_api.dart';
import '../core/auth/auth_failure_policy.dart';
import '../core/auth/auth_state.dart';
import '../core/auth/token_security.dart';
import '../core/auth/token_store.dart';
import '../core/config/constants/app_constants.dart';
import '../core/config/error_messages.dart';
import '../core/config/http_config.dart';
import '../core/config/log_config.dart';
import '../core/config/sdk_config.dart';
import '../core/network/api_endpoint_resolver.dart';
import '../core/network/endpoint_diagnostics.dart';
import '../models/auth_result.dart';
import '../models/captcha_answer.dart';
import '../panels/panel_profile.dart';
import 'sdk_modules.dart';

/// Entry point of the SDK.
///
/// One instance owns one panel connection. Build it with [FlslteSDK.initialize],
/// reach the module APIs through the getters, and release resources with
/// [dispose].
class FlslteSDK {
  FlslteSDK._(this._modules);

  /// Builds and configures an SDK instance.
  ///
  /// Throws `ConfigException` for an empty `baseUrl`, an unsupported
  /// `panelType`, or a plaintext base URL without opting in; only `xboard` and
  /// `v2board` are accepted.
  ///
  /// Supply [tokenStore] to control where the access token is persisted. Without
  /// it the SDK falls back to plaintext storage, which is unsuitable for
  /// production.
  /// Supply [messages] to override the built-in texts. Without it the SDK picks
  /// a built-in set from [language]: English for any non-Chinese tag, Chinese
  /// otherwise, matching the default panel language.
  /// [authFailurePolicy] decides what happens to the stored token when the
  /// panel rejects it with `401`/`403`; the default keeps the token and leaves
  /// the logout decision to the host.
  static Future<FlslteSDK> initialize({
    required String baseUrl,
    required String panelType,
    HttpConfig httpConfig = const HttpConfig(),
    LogConfig logConfig = const LogConfig(),
    SdkErrorMessages? messages,
    TokenStorageMode storageMode = TokenStorageMode.persistent,
    String? language,
    TokenStore? tokenStore,
    AuthFailurePolicy authFailurePolicy = AuthFailurePolicy.keepToken,
    ApiEndpointResolver? endpointResolver,
  }) async {
    final config = SdkConfig(
      baseUrl: baseUrl,
      panelType: panelType,
      httpConfig: httpConfig,
      logConfig: logConfig,
      messages: messages ?? defaultMessagesFor(language),
      storageMode: storageMode,
      language: language,
      tokenStore: tokenStore,
      authFailurePolicy: authFailurePolicy,
    ).validate();
    final modules = await SdkModules.create(
      config,
      endpointResolver: endpointResolver,
    );
    return FlslteSDK._(modules);
  }

  /// Built-in message set for [language]: Chinese for the panel default and any
  /// `zh` tag, English otherwise.
  static SdkErrorMessages defaultMessagesFor(String? language) {
    final tag = (language ?? AppConstants.defaultLanguage).toLowerCase();
    return tag.startsWith('zh')
        ? const SdkErrorMessages()
        : const SdkErrorMessages.english();
  }

  final SdkModules _modules;

  /// Active panel, either `xboard` or `v2board`.
  String get panelType => _modules.profile.type.value;

  /// Capabilities advertised by the active panel.
  PanelCapabilities get capabilities => _modules.profile.capabilities;

  /// Normalised base URL without a trailing slash.
  ///
  /// The address actually used for a request comes from the endpoint resolver;
  /// this reports the address the instance was configured with.
  String get baseUrl => _modules.baseUrl;

  /// Current state of every endpoint in the cluster.
  ///
  /// Safe to show in a diagnostics screen: it carries endpoint health only,
  /// never a token or a request body.
  Future<EndpointDiagnostics> endpointDiagnostics() =>
      _modules.resolver.diagnostics();

  Stream<AuthState> get authStateStream =>
      _modules.tokenManager.authStateStream;

  AuthState get authState => _modules.tokenManager.state;

  bool get isAuthenticated => _modules.tokenManager.isAuthenticated;

  /// Access token held in memory, or `null` when signed out.
  String? get accessToken => _modules.tokenManager.cachedToken;

  /// Protection level applied to the persisted token.
  ///
  /// A host should warn the user when this is [TokenSecurity.plaintext].
  TokenSecurity get tokenSecurity => _modules.config.effectiveTokenSecurity;

  AuthApi get auth => _modules.apis.auth;

  UserApi get user => _modules.apis.user;

  SubscriptionApi get subscription => _modules.apis.subscription;

  PlanApi get plan => _modules.apis.plan;

  OrderApi get order => _modules.apis.order;

  TicketApi get ticket => _modules.apis.ticket;

  CouponApi get coupon => _modules.apis.coupon;

  InviteApi get invite => _modules.apis.invite;

  NoticeApi get notice => _modules.apis.notice;

  KnowledgeApi get knowledge => _modules.apis.knowledge;

  AppConfigApi get appConfig => _modules.apis.appConfig;

  /// Authenticates and stores the issued access token.
  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    final result = await _modules.apis.auth.login(
      email: email,
      password: password,
    );
    await _modules.tokenManager.save(result.accessToken);
    return result;
  }

  /// Registers an account and stores the issued access token.
  Future<AuthResult> register({
    required String email,
    required String password,
    String? emailCode,
    String? inviteCode,
    CaptchaAnswer? captcha,
  }) async {
    final result = await _modules.apis.auth.register(
      email: email,
      password: password,
      emailCode: emailCode,
      inviteCode: inviteCode,
      captcha: captcha,
    );
    await _modules.tokenManager.save(result.accessToken);
    return result;
  }

  /// Stores a token obtained out of band, for example after the host redeemed
  /// a one-time login URL.
  Future<void> adoptAccessToken(String token) =>
      _modules.tokenManager.save(token);

  /// Clears the local session.
  ///
  /// Neither panel exposes a logout endpoint, so this only wipes local state.
  Future<void> logout() => _modules.tokenManager.clear();

  /// Releases the HTTP client and closes the auth state stream.
  Future<void> dispose() => _modules.dispose();
}
