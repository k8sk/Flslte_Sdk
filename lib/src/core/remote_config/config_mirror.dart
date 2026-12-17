import '../config/constants/remote_config_keys.dart';
import '../network/api_endpoint.dart';

/// One mirror root, e.g. `https://cfg-a.example/config`.
///
/// [endpoint] is optional: a host that publishes config from the panel cluster
/// can pin a mirror to an [ApiEndpoint] so it also benefits from failover.
class ConfigMirror {
  ConfigMirror({required this.id, required String rootUrl, this.endpoint})
    : rootUrl = rootUrl.endsWith('/')
          ? rootUrl.substring(0, rootUrl.length - 1)
          : rootUrl;

  final String id;
  final String rootUrl;
  final ApiEndpoint? endpoint;

  String indexUrl() => '$rootUrl/${RemoteConfigKeys.manifestFile}';

  String fileUrl(String name) => '$rootUrl/$name';

  @override
  String toString() => 'ConfigMirror($id, $rootUrl)';
}
