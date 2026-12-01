import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _panels({
  Map<String, dynamic>? health,
  List<dynamic>? endpoints,
}) => <String, dynamic>{
  'cluster_id': 'c',
  'endpoints':
      endpoints ??
      <dynamic>[
        <String, dynamic>{
          'id': 'low',
          'base_url': 'https://low.test',
          'priority': 5,
        },
        <String, dynamic>{
          'id': 'high',
          'base_url': 'https://high.test',
          'priority': 1,
        },
      ],
  'health_check': health ?? <String, dynamic>{'enabled': true},
};

void main() {
  test('health checking disabled performs no start-up probe', () async {
    var probes = 0;
    final config = PanelsConfig.tryFromJson(
      _panels(health: <String, dynamic>{'enabled': false}),
    )!;
    final resolver = PanelResolverFactory.create(
      config: config,
      probe: (_) async {
        probes++;
        return const ProbeResult.healthy(1);
      },
      logger: SdkLogger(const LogConfig()),
    )!;

    await resolver.initialize();

    expect(probes, 0, reason: 'disabled health checking must not probe');
    await resolver.dispose();
  });

  test('health checking disabled still selects by priority', () async {
    final config = PanelsConfig.tryFromJson(
      _panels(health: <String, dynamic>{'enabled': false}),
    )!;
    final resolver = PanelResolverFactory.create(
      config: config,
      probe: (_) async => const ProbeResult.healthy(1),
      logger: SdkLogger(const LogConfig()),
    )!;

    await resolver.initialize();

    expect(resolver.current!.id, 'high');
    await resolver.dispose();
  });

  test('enabled health checking does probe at start-up', () async {
    var probes = 0;
    final config = PanelsConfig.tryFromJson(_panels())!;
    final resolver = PanelResolverFactory.create(
      config: config,
      probe: (_) async {
        probes++;
        return const ProbeResult.healthy(1);
      },
      logger: SdkLogger(const LogConfig()),
    )!;

    await resolver.initialize();

    expect(probes, greaterThan(0));
    await resolver.dispose();
  });

  test('configured failure threshold reaches the resolver health', () async {
    // Five faults must not open the node when the config says ten.
    final config = PanelsConfig.tryFromJson(
      _panels(
        health: <String, dynamic>{'enabled': false, 'failure_threshold': 10},
      ),
    )!;
    final resolver =
        PanelResolverFactory.create(
              config: config,
              probe: (_) async => const ProbeResult.healthy(1),
              logger: SdkLogger(const LogConfig()),
            )!
            as ConfigEndpointResolver;
    await resolver.initialize();

    for (var i = 0; i < 5; i++) {
      resolver.recordFailure('high', const NetworkException('down'));
    }

    final diagnostics = await resolver.diagnostics();
    final high = diagnostics.endpoints.firstWhere((e) => e.id == 'high');
    expect(
      high.state,
      isNot(EndpointState.open),
      reason: '5 faults is below the configured threshold of 10',
    );
    await resolver.dispose();
  });

  test('an out-of-range failure threshold is clamped to 1', () {
    final config = PanelsConfig.tryFromJson(
      _panels(health: <String, dynamic>{'failure_threshold': 0}),
    )!;
    expect(config.health.effectiveFailureThreshold, 1);
  });

  test('an out-of-range recovery threshold is clamped to 1', () {
    final config = PanelsConfig.tryFromJson(
      _panels(health: <String, dynamic>{'recovery_threshold': -3}),
    )!;
    expect(config.health.effectiveRecoveryThreshold, 1);
  });

  test('a zero probe interval is clamped, not obeyed', () {
    expect(clampedProbeInterval(0), NetworkConstants.minimumProbeInterval);
  });
}
