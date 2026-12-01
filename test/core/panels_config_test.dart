import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _panels({
  List<dynamic>? endpoints,
  String? clusterId = 'cluster-1',
  String panelType = 'xiaoV2Board',
  Map<String, dynamic>? health,
}) => <String, dynamic>{
  'cluster_id': ?clusterId,
  'panel_type': panelType,
  'selection_strategy': 'auto',
  'health_check': health ?? <String, dynamic>{'enabled': true},
  'endpoints':
      endpoints ??
      <dynamic>[
        <String, dynamic>{
          'id': 'api-primary',
          'base_url': 'https://api.example.com',
          'priority': 1,
          'enabled': true,
        },
        <String, dynamic>{
          'id': 'api-backup',
          'base_url': 'https://api-backup.example.com',
          'priority': 2,
          'enabled': true,
        },
      ],
};

void main() {
  group('parsing', () {
    test('reads cluster, panel type and endpoints', () {
      final config = PanelsConfig.tryFromJson(_panels())!;
      expect(config.clusterId, 'cluster-1');
      expect(config.panelType, 'xiaoV2Board');
      expect(config.endpoints.map((e) => e.id), ['api-primary', 'api-backup']);
      expect(config.isUsable, isTrue);
    });

    test('sorts endpoints by priority', () {
      final config = PanelsConfig.tryFromJson(
        _panels(
          endpoints: <dynamic>[
            <String, dynamic>{
              'id': 'slow',
              'base_url': 'https://b.example.com',
              'priority': 9,
            },
            <String, dynamic>{
              'id': 'fast',
              'base_url': 'https://a.example.com',
              'priority': 1,
            },
          ],
        ),
      )!;
      expect(config.sortedEndpoints().map((e) => e.id), ['fast', 'slow']);
    });

    test('returns null when the document has no endpoints array', () {
      expect(PanelsConfig.tryFromJson(<String, dynamic>{}), isNull);
      expect(PanelsConfig.tryFromJson(null), isNull);
    });
  });

  group('fails closed', () {
    test('drops a disabled endpoint', () {
      final config = PanelsConfig.tryFromJson(
        _panels(
          endpoints: <dynamic>[
            <String, dynamic>{'id': 'on', 'base_url': 'https://a.example.com'},
            <String, dynamic>{
              'id': 'off',
              'base_url': 'https://b.example.com',
              'enabled': false,
            },
          ],
        ),
      )!;
      expect(config.endpoints.map((e) => e.id), ['on']);
      expect(config.rejected['off'], 'disabled');
    });

    test('drops a cleartext http address under the production policy', () {
      final config = PanelsConfig.tryFromJson(
        _panels(
          endpoints: <dynamic>[
            <String, dynamic>{
              'id': 'plain',
              'base_url': 'http://a.example.com',
            },
            <String, dynamic>{'id': 'bad', 'base_url': 'ftp://b.example.com'},
          ],
        ),
      )!;
      // Production default forbids cleartext, so both are rejected.
      expect(config.endpoints, isEmpty);
      expect(config.rejected['plain'], contains('cleartext'));
      expect(config.rejected['bad'], contains('invalid'));
    });

    test('keeps a cleartext http address when the policy allows it', () {
      final config = PanelsConfig.tryFromJson(
        _panels(
          endpoints: <dynamic>[
            <String, dynamic>{
              'id': 'plain',
              'base_url': 'http://a.example.com',
            },
            <String, dynamic>{'id': 'bad', 'base_url': 'ftp://b.example.com'},
          ],
        ),
        transportPolicy: const TransportPolicy.development(),
      )!;
      // ftp is still rejected even when cleartext http is allowed.
      expect(config.endpoints.map((e) => e.id), ['plain']);
      expect(config.rejected['bad'], contains('invalid'));
    });

    test('drops a duplicate id', () {
      final config = PanelsConfig.tryFromJson(
        _panels(
          endpoints: <dynamic>[
            <String, dynamic>{'id': 'dup', 'base_url': 'https://a.example.com'},
            <String, dynamic>{'id': 'dup', 'base_url': 'https://b.example.com'},
          ],
        ),
      )!;
      expect(config.endpoints, hasLength(1));
      expect(config.rejected['dup'], 'duplicate id');
    });

    test('an empty endpoint list is not usable', () {
      final config = PanelsConfig.tryFromJson(_panels(endpoints: <dynamic>[]))!;
      expect(config.isUsable, isFalse);
    });
  });

  group('health config', () {
    test('reads explicit thresholds', () {
      final config = PanelsConfig.tryFromJson(
        _panels(
          health: <String, dynamic>{
            'enabled': true,
            'interval_seconds': 120,
            'timeout_ms': 3000,
            'failure_threshold': 4,
            'recovery_threshold': 3,
          },
        ),
      )!;
      expect(config.health.intervalSeconds, 120);
      expect(config.health.timeoutMs, 3000);
      expect(config.health.failureThreshold, 4);
      expect(config.health.recoveryThreshold, 3);
    });

    test('missing health block uses safe defaults', () {
      final config = PanelsConfig.tryFromJson(<String, dynamic>{
        'cluster_id': 'c',
        'endpoints': <dynamic>[
          <String, dynamic>{'id': 'a', 'base_url': 'https://a.example.com'},
        ],
      })!;
      expect(config.health.enabled, isTrue);
      expect(config.health.intervalSeconds, 300);
    });
  });

  group('resolver factory', () {
    test('builds a resolver over the configured cluster', () async {
      final config = PanelsConfig.tryFromJson(_panels())!;
      final resolver = PanelResolverFactory.create(
        config: config,
        probe: PanelResolverFactory.alwaysHealthy,
        logger: SdkLogger(const LogConfig()),
      )!;

      await resolver.initialize();
      expect(resolver.current!.id, 'api-primary');
      expect(resolver.knownEndpoints, hasLength(2));
      await resolver.dispose();
    });

    test('returns null rather than an empty resolver', () {
      final config = PanelsConfig.tryFromJson(_panels(endpoints: <dynamic>[]))!;
      expect(
        PanelResolverFactory.create(
          config: config,
          probe: PanelResolverFactory.alwaysHealthy,
          logger: SdkLogger(const LogConfig()),
        ),
        isNull,
        reason: 'authorising nothing must not mean authorising everything',
      );
    });

    test('a published interval of zero is clamped, not obeyed', () {
      expect(clampedProbeInterval(0), NetworkConstants.minimumProbeInterval);
      expect(clampedProbeInterval(1), NetworkConstants.minimumProbeInterval);
      expect(clampedProbeInterval(600), const Duration(seconds: 600));
    });
  });
}
