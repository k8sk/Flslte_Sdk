import '../config/constants/network_constants.dart';
import '../logging/sdk_logger.dart';
import '../network/api_endpoint.dart';
import '../network/api_endpoint_resolver.dart';
import '../network/config_endpoint_resolver.dart';
import '../network/endpoint_health_checker.dart';
import '../network/probe_result.dart';
import 'panels_config.dart';

/// Builds an [ApiEndpointResolver] from a parsed `panels.json`.
///
/// A [HealthProbe] is required rather than defaulted: probing the wrong path
/// would mark healthy endpoints as down, and only the host knows a read-only
/// path its panel actually serves. When health checking is disabled the
/// resolver still selects by priority, it simply never probes.
abstract final class PanelResolverFactory {
  /// Returns a resolver, or `null` when [config] has no usable endpoint.
  ///
  /// Returning `null` rather than an empty resolver keeps the caller's
  /// fallback explicit: a configuration that authorises nothing must not
  /// silently become "use every host".
  static ApiEndpointResolver? create({
    required PanelsConfig? config,
    required HealthProbe probe,
    required SdkLogger logger,
  }) {
    if (config == null || !config.isUsable) {
      return null;
    }
    final health = config.health;
    final checker = EndpointHealthChecker(
      probe: probe,
      logger: logger,
      timeout: health.timeout,
    );
    return ConfigEndpointResolver(
      endpoints: config.sortedEndpoints(),
      clusterId: config.clusterId ?? '',
      checker: checker,
      logger: logger,
      probeInterval: health.enabled
          ? clampedProbeInterval(health.intervalSeconds)
          : Duration.zero,
    );
  }

  /// Default probe that always reports the node healthy.
  ///
  /// For a host that only wants priority ordering without probing yet. It is
  /// explicit rather than implicit so a caller opts into "no real probing".
  static Future<ProbeResult> alwaysHealthy(ApiEndpoint endpoint) async =>
      const ProbeResult.healthy(0);
}

/// Convenience for the common case: no probing, priority ordering only.
const Duration noProbing = Duration.zero;

/// The minimum interval a sweep may be configured with.
///
/// Guards against a published `interval_seconds: 0` turning into a probe storm
/// against every node.
Duration clampedProbeInterval(int seconds) {
  final proposed = Duration(seconds: seconds);
  return proposed < NetworkConstants.minimumProbeInterval
      ? NetworkConstants.minimumProbeInterval
      : proposed;
}
