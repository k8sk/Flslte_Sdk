import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

ApiEndpoint _node(String id, String baseUrl, {int priority = 1}) => ApiEndpoint(
  id: id,
  clusterId: 'cluster',
  baseUrl: baseUrl,
  priority: priority,
);

SdkLogger _logger() => SdkLogger(const LogConfig());

ConfigEndpointResolver _resolver(List<ApiEndpoint> endpoints) =>
    ConfigEndpointResolver(
      endpoints: endpoints,
      clusterId: 'cluster',
      checker: EndpointHealthChecker(
        probe: (_) async => const ProbeResult.healthy(10),
        logger: _logger(),
      ),
      logger: _logger(),
      probeInterval: Duration.zero,
    );

void main() {
  test('recorded gateway faults move traffic to the peer', () async {
    final resolver = _resolver(<ApiEndpoint>[
      _node('primary', 'https://primary.test'),
      _node('backup', 'https://backup.test', priority: 2),
    ]);
    await resolver.initialize();
    expect(resolver.current!.id, 'primary');

    for (var i = 0; i < NetworkConstants.failureThreshold; i++) {
      resolver.recordFailure(
        'primary',
        const ApiException('down', statusCode: 503),
      );
    }

    expect(resolver.current!.id, 'backup');
    await resolver.dispose();
  });

  test('a client error never disturbs a healthy endpoint', () async {
    final resolver = _resolver(<ApiEndpoint>[
      _node('primary', 'https://primary.test'),
    ]);
    await resolver.initialize();

    for (var i = 0; i < NetworkConstants.failureThreshold + 3; i++) {
      resolver.recordFailure(
        'primary',
        const ApiException('bad input', statusCode: 422),
      );
    }

    expect(resolver.current!.id, 'primary');
    final diagnostics = await resolver.diagnostics();
    expect(diagnostics.endpoints.single.state, EndpointState.healthy);
    await resolver.dispose();
  });
}
