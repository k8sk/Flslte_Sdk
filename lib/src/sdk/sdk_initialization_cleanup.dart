import '../core/auth/token_manager.dart';
import '../core/http/dio_factory.dart';
import '../core/http/http_client.dart';
import '../core/http/interceptor_installer.dart';
import '../core/logging/sdk_logger.dart';
import '../core/network/api_endpoint_resolver.dart';
import '../core/remote_config/remote_config_source.dart';

abstract final class SdkInitializationCleanup {
  static Future<void> run({
    required SdkLogger logger,
    required RemoteConfigSource? remoteConfigSource,
    required ApiEndpointResolver? suppliedResolver,
    required ApiEndpointResolver? resolver,
    required TokenManager? tokenManager,
    required DioTransport? transport,
    required InterceptorInstaller? interceptors,
    required HttpClient? client,
  }) async {
    await _attempt(logger, 'interceptors', () async => interceptors?.detach());
    await _attempt(logger, 'HTTP client', () async => client?.close());
    if (client == null && transport?.ownsDio == true) {
      await _attempt(
        logger,
        'Dio transport',
        () async => transport!.dio.close(force: true),
      );
    }
    if (remoteConfigSource != null) {
      await _attempt(
        logger,
        'remote config source',
        remoteConfigSource.dispose,
      );
    } else if (suppliedResolver == null) {
      await _attempt(logger, 'endpoint resolver', resolver?.dispose);
    }
    await _attempt(logger, 'token manager', tokenManager?.dispose);
  }

  static Future<void> _attempt(
    SdkLogger logger,
    String resource,
    Future<void> Function()? dispose,
  ) async {
    if (dispose == null) {
      return;
    }
    try {
      await dispose();
    } on Object catch (error, stackTrace) {
      logger.warning('failed to clean up $resource', error, stackTrace);
    }
  }
}
