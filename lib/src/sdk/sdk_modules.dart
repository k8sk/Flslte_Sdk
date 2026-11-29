import 'package:dio/dio.dart';

import '../core/auth/token_manager.dart';
import '../core/auth/token_store.dart';
import '../core/config/sdk_config.dart';
import '../core/http/dio_factory.dart';
import '../core/http/http_client.dart';
import '../core/http/interceptor_installer.dart';
import '../core/http/interceptors/auth_interceptor.dart';
import '../core/http/interceptors/body_interceptor.dart';
import '../core/http/interceptors/request_log_interceptor.dart';
import '../core/http/proxy_adapter.dart';
import '../core/logging/sdk_logger.dart';
import '../panels/panel_apis.dart';
import '../panels/panel_context.dart';
import '../panels/panel_profile.dart';
import '../panels/panel_registry.dart';

/// Owns every resource one `FlslteSDK` instance needs.
///
/// Kept separate from the facade so the facade only exposes the public surface
/// and stays inside the line budget.
class SdkModules {
  SdkModules._({
    required this.config,
    required this.profile,
    required this.baseUrl,
    required this.tokenManager,
    required this.apis,
    required this.logger,
    required this.client,
    required InterceptorInstaller interceptors,
  }) : _interceptors = interceptors;

  final SdkConfig config;
  final PanelProfile profile;
  final String baseUrl;
  final TokenManager tokenManager;
  final PanelApis apis;
  final SdkLogger logger;
  final HttpClient client;
  final InterceptorInstaller _interceptors;

  /// Wires the HTTP stack, the token manager and the panel APIs.
  static Future<SdkModules> create(
    SdkConfig config, {
    ProxyAdapter proxyAdapter = const NoopProxyAdapter(),
  }) async {
    final logger = SdkLogger(config.logConfig);
    final profile = PanelRegistry.resolveFromString(
      config.panelType,
      messages: config.messages,
    );
    final baseUrl = config.normalizedBaseUrl;

    final tokenManager = TokenManager(
      store: _storeFor(config, logger),
      logger: logger,
      messages: config.messages,
    );
    await tokenManager.prime();

    final transport = DioFactory(
      baseUrl: baseUrl,
      httpConfig: config.httpConfig,
      logger: logger,
      proxyAdapter: proxyAdapter,
    ).create();

    final interceptors = InterceptorInstaller.attach(
      transport.dio,
      _buildInterceptors(config, profile, tokenManager, logger, baseUrl),
      origin: _originOf(baseUrl),
      logger: logger,
    );

    final client = HttpClient(
      transport: transport,
      baseUrl: baseUrl,
      parser: profile.parser,
      messages: config.messages,
      logger: logger,
      language: config.language,
      tokenManager: tokenManager,
      authFailurePolicy: config.authFailurePolicy,
    );
    final context = PanelContext(
      client: client,
      paths: profile.paths,
      priceFormat: profile.priceFormat,
      messages: config.messages,
      logger: logger,
    );

    return SdkModules._(
      config: config,
      profile: profile,
      baseUrl: baseUrl,
      tokenManager: tokenManager,
      apis: PanelRegistry.createApis(
        type: profile.type,
        context: context,
        baseUrl: baseUrl,
      ),
      logger: logger,
      client: client,
      interceptors: interceptors,
    );
  }

  /// Takes the SDK interceptors off the Dio before everything else shuts down,
  /// so a host-owned instance is returned exactly as it was handed over.
  Future<void> dispose() async {
    _interceptors.detach();
    client.close();
    await tokenManager.dispose();
  }

  static List<Interceptor> _buildInterceptors(
    SdkConfig config,
    PanelProfile profile,
    TokenManager tokenManager,
    SdkLogger logger,
    String baseUrl,
  ) {
    final origin = _originOf(baseUrl);
    final interceptors = <Interceptor>[
      AuthInterceptor(
        tokenManager: tokenManager,
        headerStyle: profile.headerStyle,
        publicPaths: profile.paths.publicPaths,
        origin: origin,
      ),
      BodyInterceptor(
        httpConfig: config.httpConfig,
        logger: logger,
        origin: origin,
      ),
    ];
    if (config.logConfig.isEnabled) {
      interceptors.add(RequestLogInterceptor(logger, origin: origin));
    }
    return interceptors;
  }

  /// Scheme and authority of [baseUrl], the boundary every SDK interceptor
  /// uses to ignore host traffic that shares the same Dio instance.
  static String _originOf(String baseUrl) {
    final uri = Uri.tryParse(baseUrl);
    if (uri == null || uri.host.isEmpty) {
      return baseUrl;
    }
    return '${uri.scheme}://${uri.authority}';
  }

  static TokenStore _storeFor(SdkConfig config, SdkLogger logger) {
    final injected = config.tokenStore;
    if (injected != null) {
      logger.info('token store: ${injected.security.name} (host supplied)');
      return injected;
    }
    switch (config.storageMode) {
      case TokenStorageMode.memory:
        logger.info('token store: memoryOnly (default)');
        return MemoryTokenStore();
      case TokenStorageMode.persistent:
        logger.warning(
          'token store: plaintext (default). The access token is a long-lived '
          'bearer credential; inject a keystore-backed TokenStore for '
          'production.',
        );
        return PrefsTokenStore(logger, messages: config.messages);
    }
  }
}
