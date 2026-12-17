import 'dart:convert';

import '../config/constants/remote_config_keys.dart';
import '../logging/sdk_logger.dart';
import '../network/api_endpoint_resolver.dart';
import '../network/probe_result.dart';
import '../network/transport_policy.dart';
import 'config_snapshot.dart';
import 'panel_resolver_factory.dart';
import 'panels_config.dart';
import 'remote_config_source_factory.dart';

class RemoteConfigResolverPreparer {
  RemoteConfigResolverPreparer({
    required String fallbackClusterId,
    required String panelType,
    required HealthProbe probe,
    required SdkLogger logger,
    required TransportPolicy transportPolicy,
    required bool Function() isDisposed,
  }) : _fallbackClusterId = fallbackClusterId,
       _panelType = panelType,
       _probe = probe,
       _logger = logger,
       _transportPolicy = transportPolicy,
       _isDisposed = isDisposed;

  final String _fallbackClusterId;
  final String _panelType;
  final HealthProbe _probe;
  final SdkLogger _logger;
  final TransportPolicy _transportPolicy;
  final bool Function() _isDisposed;
  _PreparedResolver? _prepared;

  Future<bool> prepare(VerifiedSnapshot snapshot) async {
    final bytes = snapshot.files[RemoteConfigKeys.panelsFile];
    if (bytes == null) {
      return false;
    }
    final panels = _parseSnapshotPanels(bytes);
    if (panels == null || !panels.isUsable) {
      return false;
    }
    final resolver = _buildRemoteResolver(panels);
    if (resolver == null) {
      return false;
    }
    await resolver.initialize();
    if (_isDisposed() || resolver.current == null) {
      await resolver.dispose();
      return false;
    }
    await discard();
    _prepared = _PreparedResolver(snapshot.generation, resolver);
    return true;
  }

  Future<ApiEndpointResolver?> activate(String raw, int? generation) async {
    final prepared = _prepared;
    final resolver = prepared?.generation == generation
        ? prepared!.resolver
        : _buildFromText(raw);
    if (resolver == null) {
      return null;
    }
    if (!identical(prepared?.resolver, resolver)) {
      await resolver.initialize();
    }
    if (_isDisposed() || resolver.current == null) {
      await resolver.dispose();
      return null;
    }
    if (identical(prepared?.resolver, resolver)) {
      _prepared = null;
    }
    return resolver;
  }

  Future<void> discard() async {
    final prepared = _prepared;
    _prepared = null;
    await prepared?.resolver.dispose();
  }

  PanelsConfig? _parseSnapshotPanels(List<int> bytes) {
    try {
      return _parsePanels(utf8.decode(bytes));
    } on FormatException {
      return null;
    }
  }

  ApiEndpointResolver? _buildFromText(String raw) {
    final panels = _parsePanels(raw);
    if (panels == null || !panels.isUsable) {
      return null;
    }
    return _buildRemoteResolver(panels);
  }

  PanelsConfig? _parsePanels(String raw) {
    try {
      return PanelsConfig.tryFromJson(
        jsonDecode(raw),
        transportPolicy: _transportPolicy,
      );
    } on FormatException catch (error) {
      _logger.warning('panels.json is malformed: $error');
      return null;
    }
  }

  ApiEndpointResolver? _buildRemoteResolver(PanelsConfig panels) {
    final clusterId = panels.clusterId?.trim();
    if (clusterId == null || clusterId.isEmpty) {
      _logger.warning('remote panels.json has no cluster_id');
      return null;
    }
    if (clusterId != _fallbackClusterId) {
      _logger.warning(
        'remote cluster $clusterId does not match $_fallbackClusterId',
      );
      return null;
    }
    final panelType = panels.panelType?.trim();
    if (panelType == null || panelType.isEmpty) {
      _logger.warning('remote panels.json has no panel_type');
      return null;
    }
    if (!RemoteConfigSourceFactory.matchesPanelType(panelType, _panelType)) {
      _logger.warning(
        'remote panel type $panelType does not match $_panelType',
      );
      return null;
    }
    return PanelResolverFactory.create(
      config: panels,
      probe: _probe,
      logger: _logger,
      transportPolicy: _transportPolicy,
    );
  }
}

class _PreparedResolver {
  const _PreparedResolver(this.generation, this.resolver);

  final int generation;
  final ApiEndpointResolver resolver;
}
