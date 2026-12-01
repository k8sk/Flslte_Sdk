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
import '../core/network/api_endpoint_resolver.dart';
import '../core/network/config_endpoint_resolver.dart';
import '../core/network/endpoint_origin.dart';
import '../core/network/fixed_endpoint_resolver.dart';
import '../core/network/transport_policy.dart';
import '../panels/panel_apis.dart';
import '../panels/panel_context.dart';
import '../panels/panel_profile.dart';
import '../panels/panel_registry.dart';
import '../panels/path_safety.dart';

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
    required ApiEndpointResolver resolver,
    required bool ownsResolver,
  }) : _interceptors = interceptors,
       _resolver = resolver,
       _ownsResolver = ownsResolver;

  final SdkConfig config;
  final PanelProfile profile;
  final String baseUrl;
  final TokenManager tokenManager;
  final PanelApis apis;
  final SdkLogger logger;
  final HttpClient client;
  final InterceptorInstaller _interceptors;
  final ApiEndpointResolver _resolver;

  /// `true` when the SDK built the resolver and must therefore dispose it.
  final bool _ownsResolver;

  /// The endpoint manager behind this instance.
  ApiEndpointResolver get resolver => _resolver;

  /// Wires the HTTP stack, the token manager and the panel APIs.
  static Future<SdkModules> create(
    SdkConfig config, {
    ProxyAdapter proxyAdapter = const NoopProxyAdapter(),
    ApiEndpointResolver? endpointResolver,
  }) async {
    final logger = SdkLogger(config.logConfig);
    final profile = PanelRegistry.resolveFromString(
      config.panelType,
      messages: config.messages,
    );
    final baseUrl = config.normalizedBaseUrl;

    final resolver =
        endpointResolver ??
        FixedEndpointResolver(baseUrl: baseUrl, panelType: profile.type.value);
    await resolver.initialize();
    final origins = _originsOf(resolver);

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
      _buildInterceptors(config, profile, tokenManager, logger, origins),
      origins: origins,
      logger: logger,
    );

    final client = HttpClient(
      transport: transport,
      resolver: resolver,
      parser: profile.parser,
      messages: config.messages,
      logger: logger,
      language: config.language,
      tokenManager: tokenManager,
      authFailurePolicy: config.authFailurePolicy,
      reporter: _reporterFor(resolver, logger),
      // The legacy opt-in must reach the transport policy, or a host that was
      // deliberately running against a local plaintext panel would break.
      // `allowInsecureBaseUrl` defaults to false, so production is unaffected.
      transportPolicy: TransportPolicy.withInsecureHttp(
        allowed: config.httpConfig.allowInsecureBaseUrl,
      ),
    );
    final context = PanelContext(
      client: client,
      paths: profile.paths,
      priceFormat: profile.priceFormat,
      messages: config.messages,
      logger: logger,
      retrySafety: buildPathSafety(profile.paths),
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
      resolver: resolver,
      ownsResolver: endpointResolver == null,
    );
  }

  /// Takes the SDK interceptors off the Dio before everything else shuts down,
  /// so a host-owned instance is returned exactly as it was handed over.
  Future<void> dispose() async {
    _interceptors.detach();
    client.close();
    if (_ownsResolver) {
      await _resolver.dispose();
    }
    await tokenManager.dispose();
  }

  /// Reports request failures to a resolver that tracks health.
  ///
  /// A fixed single-address resolver has nothing to fail over to, so the hook
  /// is left unset and the check stays a cheap null test.
  static EndpointReporter? _reporterFor(
    ApiEndpointResolver resolver,
    SdkLogger logger,
  ) {
    if (resolver is! ConfigEndpointResolver) {
      return null;
    }
    return resolver.recordFailure;
  }

  static List<Interceptor> _buildInterceptors(
    SdkConfig config,
    PanelProfile profile,
    TokenManager tokenManager,
    SdkLogger logger,
    Set<EndpointOrigin>? origins,
  ) {
    final interceptors = <Interceptor>[
      AuthInterceptor(
        tokenManager: tokenManager,
        headerStyle: profile.headerStyle,
        publicPaths: profile.paths.publicPaths,
        origins: origins,
      ),
      BodyInterceptor(
        httpConfig: config.httpConfig,
        logger: logger,
        origins: origins,
      ),
    ];
    if (config.logConfig.isEnabled) {
      interceptors.add(RequestLogInterceptor(logger, origins: origins));
    }
    return interceptors;
  }

  /// Origins every SDK interceptor is allowed to act on.
  ///
  /// Every endpoint the resolver declares contributes, so a token may travel to
  /// any node of the cluster and to nowhere else. A resolver that switches to
  /// an undeclared origin therefore gets no token there and no body decoding,
  /// which fails louder than a silent leak.
  ///
  /// An empty set is returned — never `null` — when nothing is authorised. The
  /// difference matters: `null` means "act on every request", and an empty
  /// origin set would turn a host-owned `Dio` into one where every third-party
  /// request loses its own `Authorization` header. Matching nothing is the
  /// intended outcome here.
  static Set<EndpointOrigin> _originsOf(ApiEndpointResolver resolver) {
    final origins = <EndpointOrigin>{};
    for (final endpoint in resolver.knownEndpoints) {
      final origin = endpoint.origin;
      if (origin != null) {
        origins.add(origin);
      }
    }
    final current = resolver.current?.origin;
    if (current != null) {
      origins.add(current);
    }
    return origins;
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
