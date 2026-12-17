import '../config/constants/remote_config_keys.dart';
import '../error/flslte_exception.dart';
import '../logging/sdk_logger.dart';
import '../network/api_endpoint.dart';
import '../network/api_endpoint_resolver.dart';
import '../network/probe_result.dart';
import '../network/transport_policy.dart';
import 'config_fetcher.dart';
import 'config_mirror.dart';
import 'config_signature.dart';
import 'config_snapshot.dart';
import 'config_validator.dart';
import 'panel_resolver_factory.dart';
import 'remote_config_manager.dart';

/// Creates remote configuration runtime components from bootstrap inputs.
abstract final class RemoteConfigSourceFactory {
  /// Normalizes mirror roots and manifest URLs, removing duplicates.
  static List<String> normalizeMirrors(List<String> mirrors) {
    final normalized = <String>[];
    for (final raw in mirrors) {
      final value = normalizeMirrorRoot(raw);
      if (value != null && !normalized.contains(value)) {
        normalized.add(value);
      }
    }
    return List<String>.unmodifiable(normalized);
  }

  /// Builds the signed-manifest loader, or `null` when no mirrors are set.
  static RemoteConfigManager? createManager({
    required List<String> mirrors,
    required ConfigSnapshotStore store,
    required SdkLogger logger,
    required ConfigFetcher fetch,
    required ConfigSignatureVerifier verifier,
    required int maxSchemaVersion,
    required Duration? graceForExpiry,
    required Duration fetchTimeout,
    required DateTime Function() clock,
    Future<bool> Function(VerifiedSnapshot snapshot)? validateSnapshot,
  }) {
    if (mirrors.isEmpty) {
      return null;
    }
    if (fetchTimeout <= Duration.zero) {
      throw const ConfigException('Config fetch timeout must be positive');
    }
    Future<List<int>> fetchWithTimeout(String url) =>
        fetch(url).timeout(fetchTimeout);
    final validator = ConfigValidator(
      verifier: verifier,
      fetch: fetchWithTimeout,
      logger: logger,
      schemaPolicy: ConfigSchemaPolicy(
        maxVersion: maxSchemaVersion,
        graceForExpiry: graceForExpiry,
      ),
    );
    return RemoteConfigManager(
      mirrors: <ConfigMirror>[
        for (var index = 0; index < mirrors.length; index++)
          ConfigMirror(id: 'mirror-$index', rootUrl: mirrors[index]),
      ],
      validator: validator,
      store: store,
      logger: logger,
      requiredFiles: const <String>{RemoteConfigKeys.panelsFile},
      validateSnapshot: validateSnapshot,
      fetch: fetchWithTimeout,
      clock: clock,
    );
  }

  /// Builds the built-in resolver, including multi-endpoint failover.
  static Future<ApiEndpointResolver> createFallback({
    required List<ApiEndpoint> endpoints,
    required String? baseUrl,
    required String clusterId,
    required String panelType,
    required HealthProbe probe,
    required SdkLogger logger,
    required TransportPolicy transportPolicy,
  }) async {
    final configured = endpoints.isEmpty
        ? _singleEndpoint(baseUrl, clusterId, panelType)
        : endpoints;
    if (configured.isEmpty) {
      throw const ConfigException('Remote config requires a fallback endpoint');
    }
    final resolver = PanelResolverFactory.createFromEndpoints(
      endpoints: configured,
      clusterId: clusterId,
      probe: probe,
      logger: logger,
      transportPolicy: transportPolicy,
    );
    if (resolver == null) {
      throw const ConfigException('No valid fallback endpoint is available');
    }
    await _initializeFallback(resolver, logger);
    return resolver;
  }

  static Future<void> _initializeFallback(
    ApiEndpointResolver resolver,
    SdkLogger logger,
  ) async {
    try {
      await resolver.initialize();
      if (resolver.knownEndpoints.isEmpty) {
        throw const ConfigException('No valid fallback endpoint is available');
      }
    } on Object catch (error, stackTrace) {
      try {
        await resolver.dispose();
      } on Object catch (disposeError, disposeStackTrace) {
        logger.warning(
          'failed to dispose fallback resolver',
          disposeError,
          disposeStackTrace,
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  /// Normalizes a mirror root or a full `index.json` URL.
  static String? normalizeMirrorRoot(String raw) {
    final trimmed = raw.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return null;
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') {
      return null;
    }
    final segments = uri.pathSegments;
    final root =
        segments.isNotEmpty && segments.last == RemoteConfigKeys.manifestFile
        ? uri.replace(pathSegments: segments.take(segments.length - 1))
        : uri;
    final value = root.toString();
    return value.endsWith('/') ? value.substring(0, value.length - 1) : value;
  }

  /// Compares supported aliases for the same V2Board panel family.
  static bool matchesPanelType(String left, String right) {
    final first = left.trim().toLowerCase();
    final second = right.trim().toLowerCase();
    if (first == second) {
      return true;
    }
    const aliases = <String>{'xiaov2board', 'v2board'};
    return aliases.contains(first) && aliases.contains(second);
  }

  static List<ApiEndpoint> _singleEndpoint(
    String? baseUrl,
    String clusterId,
    String panelType,
  ) {
    if (baseUrl == null || baseUrl.trim().isEmpty) {
      return const <ApiEndpoint>[];
    }
    return <ApiEndpoint>[
      ApiEndpoint(
        id: 'built-in',
        clusterId: clusterId,
        baseUrl: baseUrl,
        priority: 1,
        panelType: panelType,
      ),
    ];
  }
}
