import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

ApiEndpoint _endpoint(
  String id, {
  int priority = 1,
  String baseUrl = 'https://panel.test',
}) => ApiEndpoint(
  id: id,
  clusterId: 'cluster',
  baseUrl: baseUrl,
  priority: priority,
);

EndpointHealth _healthy({int? latency}) =>
    EndpointHealth(state: EndpointState.healthy, latencyMillis: latency);

void main() {
  const selector = EndpointSelector();

  group('priority', () {
    test('a lower priority number wins even when it is slower', () {
      final primary = _endpoint('primary', priority: 1);
      final backup = _endpoint('backup', priority: 2);
      final health = <String, EndpointHealth>{
        'primary': _healthy(latency: 300),
        'backup': _healthy(latency: 10),
      };
      final chosen = selector.select(
        endpoints: [primary, backup],
        health: health,
      );
      expect(chosen!.id, 'primary');
    });

    test('never picks an open endpoint', () {
      final primary = _endpoint('primary');
      final backup = _endpoint('backup', priority: 2);
      final health = <String, EndpointHealth>{
        'primary': EndpointHealth(state: EndpointState.open),
        'backup': _healthy(latency: 10),
      };
      final chosen = selector.select(
        endpoints: [primary, backup],
        health: health,
      );
      expect(chosen!.id, 'backup');
    });

    test('returns null when every endpoint is out', () {
      final health = <String, EndpointHealth>{
        'primary': EndpointHealth(state: EndpointState.open),
        'backup': EndpointHealth(state: EndpointState.unhealthy),
      };
      expect(
        selector.select(
          endpoints: [_endpoint('primary'), _endpoint('backup')],
          health: health,
        ),
        isNull,
      );
    });
  });

  group('latency tie-break', () {
    test('an unprobed peer loses to a measured one at the same priority', () {
      final a = _endpoint('a');
      final b = _endpoint('b');
      final health = <String, EndpointHealth>{
        'a': EndpointHealth(),
        'b': _healthy(latency: 50),
      };
      final chosen = selector.select(endpoints: [a, b], health: health);
      expect(chosen!.id, 'b');
    });

    test('with no health data, the lowest id breaks the tie', () {
      final chosen = selector.select(
        endpoints: [_endpoint('b'), _endpoint('a')],
        health: <String, EndpointHealth>{},
      );
      expect(chosen!.id, 'a');
    });
  });

  group('sticky selection', () {
    test(
      'keeps the current healthy endpoint instead of flapping on latency',
      () {
        final primary = _endpoint('primary');
        final backup = _endpoint('backup');
        // backup measured lower latency, but primary is the current pick and is
        // still healthy, so a single measurement must not move traffic.
        final health = <String, EndpointHealth>{
          'primary': _healthy(latency: 120),
          'backup': _healthy(latency: 20),
        };
        final chosen = selector.select(
          endpoints: [primary, backup],
          health: health,
          currentId: 'primary',
        );
        expect(chosen!.id, 'primary');
      },
    );

    test(
      'moves off a degraded current endpoint when a healthy peer exists',
      () {
        final primary = _endpoint('primary');
        final backup = _endpoint('backup');
        final health = <String, EndpointHealth>{
          'primary': EndpointHealth(state: EndpointState.degraded),
          'backup': _healthy(latency: 40),
        };
        final chosen = selector.select(
          endpoints: [primary, backup],
          health: health,
          currentId: 'primary',
        );
        expect(chosen!.id, 'backup');
      },
    );

    test('follows priority: a now-healthy higher priority takes over', () {
      final primary = _endpoint('primary', priority: 1);
      final backup = _endpoint('backup', priority: 2);
      final health = <String, EndpointHealth>{
        'primary': _healthy(latency: 40),
        'backup': _healthy(latency: 20),
      };
      final chosen = selector.select(
        endpoints: [primary, backup],
        health: health,
        currentId: 'backup',
      );
      expect(chosen!.id, 'primary');
    });
  });
}
