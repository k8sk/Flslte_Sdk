import 'package:dio/dio.dart';

import '../core/auth/token_manager.dart';
import '../core/auth/token_store.dart';
import '../core/config/sdk_config.dart';
import '../core/error/flslte_exception.dart';
import '../core/http/dio_factory.dart';
import '../core/http/http_client.dart';
import '../core/http/interceptor_installer.dart';
import '../core/http/interceptors/auth_interceptor.dart';
import '../core/http/interceptors/body_interceptor.dart';
import '../core/http/interceptors/request_log_interceptor.dart';
import '../core/http/proxy_adapter.dart';
import '../core/logging/sdk_logger.dart';
import '../core/network/api_endpoint_resolver.dart';
import '../core/network/endpoint_origin.dart';
import '../core/network/fixed_endpoint_resolver.dart';
import '../core/network/transport_policy.dart';
import '../core/remote_config/remote_config_source.dart';
import '../panels/panel_apis.dart';
import '../panels/panel_context.dart';
import '../panels/panel_profile.dart';
import '../panels/panel_registry.dart';
import '../panels/path_safety.dart';
import 'sdk_initialization_cleanup.dart';

class SdkModuleParts {
  const SdkModuleParts({
    required this.profile,
    required this.baseUrl,
    required this.tokenManager,
    required this.apis,
    required this.logger,
    required this.client,
    required this.interceptors,
    required this.resolver,
    required this.ownsResolver,
    required this.remoteConfigSource,
  });

  final PanelProfile profile;
  final String baseUrl;
  final TokenManager tokenManager;
  final PanelApis apis;
  final SdkLogger logger;
  final HttpClient client;
  final InterceptorInstaller interceptors;
  final ApiEndpointResolver resolver;
  final bool ownsResolver;
  final RemoteConfigSource? remoteConfigSource;
}

class SdkModulesInitializer {
  SdkModulesInitializer({
    required this.config,
    required this.logger,
    required this.profile,
    required this.baseUrl,
    required this.proxyAdapter,
    required this.endpointResolver,
    required this.remoteConfigSource,
  });

  final SdkConfig config;
  final SdkLogger logger;
  final PanelProfile profile;
  final String baseUrl;
  final ProxyAdapter proxyAdapter;
  final ApiEndpointResolver? endpointResolver;
  final RemoteConfigSource? remoteConfigSource;

  ApiEndpointResolver? _createdResolver;
  TokenManager? _createdTokenManager;
  DioTransport? _createdTransport;
  InterceptorInstaller? _createdInterceptors;
  HttpClient? _createdClient;

  Future<SdkModuleParts> create() async {
    if (endpointResolver != null && remoteConfigSource != null) {
      throw const ConfigException('Choose one endpoint configuration source');
    }
    try {
      final resolver = await _createResolver();
      final tokenManager = await _createTokenManager();
      final transport = _createTransport();
      final interceptors = _attachInterceptors(
        resolver,
        tokenManager,
        transport,
      );
      final client = _createClient(resolver, tokenManager, transport);
      final apis = _createApis(client);
      return SdkModuleParts(
        profile: profile,
        baseUrl: baseUrl,
        tokenManager: tokenManager,
        apis: apis,
        logger: logger,
        client: client,
        interceptors: interceptors,
        resolver: resolver,
        ownsResolver: endpointResolver == null,
        remoteConfigSource: remoteConfigSource,
      );
    } on Object catch (error, stackTrace) {
      await _cleanup();
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<ApiEndpointResolver> _createResolver() async {
    final source = remoteConfigSource;
    if (source != null) {
      await source.load();
      final resolver = source.resolver;
      if (resolver == null) {
        throw const ConfigException('Remote config source has no resolver');
      }
      _createdResolver = resolver;
      return resolver;
    }
    final resolver =
        endpointResolver ??
        FixedEndpointResolver(baseUrl: baseUrl, panelType: profile.type.value);
    _createdResolver = resolver;
    await resolver.initialize();
    return resolver;
  }

  Future<TokenManager> _createTokenManager() async {
    final store = config.tokenStore ?? _defaultTokenStore();
    final manager = TokenManager(
      store: store,
      logger: logger,
      messages: config.messages,
    );
    _createdTokenManager = manager;
    await manager.prime();
    return manager;
  }

  TokenStore _defaultTokenStore() {
    switch (config.storageMode) {
      case TokenStorageMode.memory:
        logger.info('token store: memoryOnly (default)');
        return MemoryTokenStore();
      case TokenStorageMode.persistent:
        logger.warning(
          'token store: plaintext (default). Inject a keystore-backed store '
          'for production.',
        );
        return PrefsTokenStore(logger, messages: config.messages);
    }
  }

  DioTransport _createTransport() {
    final transport = DioFactory(
      baseUrl: baseUrl,
      httpConfig: config.httpConfig,
      logger: logger,
      proxyAdapter: proxyAdapter,
    ).create();
    _createdTransport = transport;
    return transport;
  }

  InterceptorInstaller _attachInterceptors(
    ApiEndpointResolver resolver,
    TokenManager tokenManager,
    DioTransport transport,
  ) {
    final origins = _originsOf(resolver);
    final interceptors = <Interceptor>[
      AuthInterceptor(
        tokenManager: tokenManager,
        headerStyle: profile.headerStyle,
        publicPaths: profile.paths.publicPaths,
        origins: origins,
        originsProvider: () => _originsOf(resolver),
      ),
      BodyInterceptor(
        httpConfig: config.httpConfig,
        logger: logger,
        origins: origins,
        originsProvider: () => _originsOf(resolver),
      ),
    ];
    if (config.logConfig.isEnabled) {
      interceptors.add(
        RequestLogInterceptor(
          logger,
          origins: origins,
          originsProvider: () => _originsOf(resolver),
        ),
      );
    }
    final installer = InterceptorInstaller.attach(
      transport.dio,
      interceptors,
      origins: origins,
      logger: logger,
    );
    _createdInterceptors = installer;
    return installer;
  }

  HttpClient _createClient(
    ApiEndpointResolver resolver,
    TokenManager tokenManager,
    DioTransport transport,
  ) {
    final client = HttpClient(
      transport: transport,
      resolver: resolver,
      parser: profile.parser,
      messages: config.messages,
      logger: logger,
      language: config.language,
      tokenManager: tokenManager,
      authFailurePolicy: config.authFailurePolicy,
      transportPolicy: TransportPolicy.withInsecureHttp(
        allowed: config.httpConfig.allowInsecureBaseUrl,
      ),
    );
    _createdClient = client;
    return client;
  }

  PanelApis _createApis(HttpClient client) {
    final context = PanelContext(
      client: client,
      paths: profile.paths,
      priceFormat: profile.priceFormat,
      messages: config.messages,
      logger: logger,
      retrySafety: buildPathSafety(profile.paths),
    );
    return PanelRegistry.createApis(
      type: profile.type,
      context: context,
      baseUrl: baseUrl,
    );
  }

  static Set<EndpointOrigin> _originsOf(ApiEndpointResolver resolver) {
    final origins = <EndpointOrigin>{};
    for (final endpoint in resolver.knownEndpoints) {
      final origin = endpoint.origin;
      if (origin != null) {
        origins.add(origin);
      }
    }
    return origins;
  }

  Future<void> _cleanup() => SdkInitializationCleanup.run(
    logger: logger,
    remoteConfigSource: remoteConfigSource,
    suppliedResolver: endpointResolver,
    resolver: _createdResolver,
    tokenManager: _createdTokenManager,
    transport: _createdTransport,
    interceptors: _createdInterceptors,
    client: _createdClient,
  );
}
