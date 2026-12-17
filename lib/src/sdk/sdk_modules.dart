import '../core/auth/token_manager.dart';
import '../core/config/sdk_config.dart';
import '../core/http/http_client.dart';
import '../core/http/interceptor_installer.dart';
import '../core/http/proxy_adapter.dart';
import '../core/logging/sdk_logger.dart';
import '../core/network/api_endpoint_resolver.dart';
import '../core/remote_config/remote_config_source.dart';
import '../core/remote_config/remote_config_source_state.dart';
import '../panels/panel_apis.dart';
import '../panels/panel_profile.dart';
import '../panels/panel_registry.dart';
import 'sdk_modules_initializer.dart';

/// Owns the resources and panel APIs for one SDK instance.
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
    required RemoteConfigSource? remoteConfigSource,
  }) : _interceptors = interceptors,
       _resolver = resolver,
       _ownsResolver = ownsResolver,
       _remoteConfigSource = remoteConfigSource;

  final SdkConfig config;
  final PanelProfile profile;
  final String baseUrl;
  final TokenManager tokenManager;
  final PanelApis apis;
  final SdkLogger logger;
  final HttpClient client;
  final InterceptorInstaller _interceptors;
  final ApiEndpointResolver _resolver;
  final bool _ownsResolver;
  final RemoteConfigSource? _remoteConfigSource;

  /// Resolver used by panel requests.
  ApiEndpointResolver get resolver => _resolver;

  /// Builds the endpoint, transport, auth, and panel modules.
  static Future<SdkModules> create(
    SdkConfig config, {
    ProxyAdapter proxyAdapter = const NoopProxyAdapter(),
    ApiEndpointResolver? endpointResolver,
    RemoteConfigSource? remoteConfigSource,
  }) async {
    final logger = SdkLogger(config.logConfig);
    final profile = PanelRegistry.resolveFromString(
      config.panelType,
      messages: config.messages,
    );
    final parts = await SdkModulesInitializer(
      config: config,
      logger: logger,
      profile: profile,
      baseUrl: config.normalizedBaseUrl,
      proxyAdapter: proxyAdapter,
      endpointResolver: endpointResolver,
      remoteConfigSource: remoteConfigSource,
    ).create();
    return SdkModules._(
      config: config,
      profile: parts.profile,
      baseUrl: parts.baseUrl,
      tokenManager: parts.tokenManager,
      apis: parts.apis,
      logger: parts.logger,
      client: parts.client,
      interceptors: parts.interceptors,
      resolver: parts.resolver,
      ownsResolver: parts.ownsResolver,
      remoteConfigSource: parts.remoteConfigSource,
    );
  }

  /// Releases SDK-owned resources.
  Future<void> dispose() async {
    _interceptors.detach();
    client.close();
    if (_remoteConfigSource != null) {
      await _remoteConfigSource.dispose();
    } else if (_ownsResolver) {
      await _resolver.dispose();
    }
    await tokenManager.dispose();
  }

  Future<RemoteConfigRefreshState> refreshRemoteConfig() {
    final source = _remoteConfigSource;
    return source == null
        ? Future<RemoteConfigRefreshState>.value(
            RemoteConfigRefreshState.unavailable,
          )
        : source.refresh();
  }
}
