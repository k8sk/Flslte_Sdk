import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

/// A probe whose answers the test controls per endpoint id.
class _FakeProbe {
  final Map<String, ProbeResult> replies = <String, ProbeResult>{};
  final List<String> probed = <String>[];

  Future<ProbeResult> call(ApiEndpoint endpoint) async {
    probed.add(endpoint.id);
    return replies[endpoint.id] ?? const ProbeResult.healthy(50);
  }
}

ApiEndpoint _endpoint(
  String id, {
  int priority = 1,
  String cluster = 'cluster',
  String baseUrl = 'https://panel.test',
}) => ApiEndpoint(
  id: id,
  clusterId: cluster,
  baseUrl: baseUrl,
  priority: priority,
);

SdkLogger _logger() => SdkLogger(const LogConfig());

ConfigEndpointResolver _resolver(
  List<ApiEndpoint> endpoints,
  _FakeProbe probe, {
  String clusterId = 'cluster',
}) => ConfigEndpointResolver(
  endpoints: endpoints,
  clusterId: clusterId,
  checker: EndpointHealthChecker(probe: probe.call, logger: _logger()),
  logger: _logger(),
  probeInterval: Duration.zero,
);

void main() {
  group('configuration', () {
    test('drops endpoints from another cluster', () async {
      final probe = _FakeProbe();
      final resolver = _resolver([
        _endpoint('mine', baseUrl: 'https://a.test'),
        _endpoint('theirs', cluster: 'other', baseUrl: 'https://b.test'),
      ], probe);

      expect(resolver.endpoints.map((e) => e.id), ['mine']);
      await resolver.dispose();
    });

    test('drops an endpoint with an unusable address', () async {
      final probe = _FakeProbe();
      final resolver = _resolver([
        _endpoint('good', baseUrl: 'https://a.test'),
        _endpoint('bad', baseUrl: 'not a url'),
      ], probe);

      expect(resolver.endpoints.map((e) => e.id), ['good']);
      await resolver.dispose();
    });
  });

  group('initialize', () {
    test('probes every endpoint and selects the highest priority', () async {
      final probe = _FakeProbe()
        ..replies['primary'] = const ProbeResult.healthy(80)
        ..replies['backup'] = const ProbeResult.healthy(20);
      final resolver = _resolver([
        _endpoint('primary', baseUrl: 'https://a.test'),
        _endpoint('backup', priority: 2, baseUrl: 'https://b.test'),
      ], probe);

      await resolver.initialize();

      expect(probe.probed, containsAll(<String>['primary', 'backup']));
      expect(resolver.current!.id, 'primary');
      await resolver.dispose();
    });

    test('one fault degrades the primary without switching (sticky)', () async {
      final probe = _FakeProbe()
        ..replies['primary'] = const ProbeResult.fault('dns');
      final resolver = _resolver([
        _endpoint('primary', baseUrl: 'https://a.test'),
        _endpoint('backup', priority: 2, baseUrl: 'https://b.test'),
      ], probe);

      await resolver.initialize();

      // The spec switches only after the failure threshold; one fault leaves
      // the primary degraded but still the highest-priority usable node.
      expect(resolver.current!.id, 'primary');
      final diag = await resolver.diagnostics();
      final primary = diag.endpoints.firstWhere((e) => e.id == 'primary');
      expect(primary.state, EndpointState.degraded);
      await resolver.dispose();
    });

    test(
      'switches at the failure threshold and emits once on the stream',
      () async {
        final probe = _FakeProbe()
          ..replies['primary'] = const ProbeResult.fault('dns');
        final resolver = _resolver([
          _endpoint('primary', baseUrl: 'https://a.test'),
          _endpoint('backup', priority: 2, baseUrl: 'https://b.test'),
        ], probe);
        final seen = <String>[];

        await resolver.initialize();
        expect(resolver.current!.id, 'primary');

        // Listen after the initial pick so only the switch is observed.
        final sub = resolver.currentStream.listen((e) => seen.add(e.id));

        // Two more consecutive faults reach the threshold and open the primary.
        await resolver.refreshHealth();
        await resolver.refreshHealth();
        await Future<void>.delayed(Duration.zero);

        expect(resolver.current!.id, 'backup');
        expect(seen, ['backup']);
        await sub.cancel();
        await resolver.dispose();
      },
    );
  });

  group('failover and recovery', () {
    test('does not route to a node that keeps faulting', () async {
      final probe = _FakeProbe()
        ..replies['primary'] = const ProbeResult.fault('reset');
      final resolver = _resolver([
        _endpoint('primary', baseUrl: 'https://a.test'),
        _endpoint('backup', priority: 2, baseUrl: 'https://b.test'),
      ], probe);

      await resolver.initialize();
      // Two more sweeps push the primary past the failure threshold.
      await resolver.refreshHealth();
      await resolver.refreshHealth();

      expect(resolver.current!.id, 'backup');
      final diag = await resolver.diagnostics();
      final primary = diag.endpoints.firstWhere((e) => e.id == 'primary');
      expect(primary.state, EndpointState.open);
      await resolver.dispose();
    });

    test('recordFailure moves traffic off the active endpoint', () async {
      final probe = _FakeProbe();
      final resolver = _resolver([
        _endpoint('primary', baseUrl: 'https://a.test'),
        _endpoint('backup', priority: 2, baseUrl: 'https://b.test'),
      ], probe);

      await resolver.initialize();
      expect(resolver.current!.id, 'primary');

      for (var i = 0; i < NetworkConstants.failureThreshold; i++) {
        resolver.recordFailure(
          'primary',
          const NetworkException('connection reset'),
        );
      }

      expect(resolver.current!.id, 'backup');
      await resolver.dispose();
    });

    test('a client error leaves the active endpoint healthy', () async {
      final probe = _FakeProbe();
      final resolver = _resolver([
        _endpoint('primary', baseUrl: 'https://a.test'),
        _endpoint('backup', priority: 2, baseUrl: 'https://b.test'),
      ], probe);

      await resolver.initialize();
      for (var i = 0; i < NetworkConstants.failureThreshold + 2; i++) {
        resolver.recordFailure(
          'primary',
          const ApiException('bad request', statusCode: 400),
        );
      }

      expect(resolver.current!.id, 'primary');
      await resolver.dispose();
    });

    test('forceFailover abandons the active endpoint', () async {
      final probe = _FakeProbe();
      final resolver = _resolver([
        _endpoint('primary', baseUrl: 'https://a.test'),
        _endpoint('backup', priority: 2, baseUrl: 'https://b.test'),
      ], probe);

      await resolver.initialize();
      await resolver.forceFailover();

      expect(resolver.current!.id, 'backup');
      await resolver.dispose();
    });

    test('diagnostics reports every endpoint and the current one', () async {
      final probe = _FakeProbe();
      final resolver = _resolver([
        _endpoint('primary', baseUrl: 'https://a.test'),
        _endpoint('backup', priority: 2, baseUrl: 'https://b.test'),
      ], probe);

      await resolver.initialize();
      final diag = await resolver.diagnostics();

      expect(diag.clusterId, 'cluster');
      expect(diag.currentId, 'primary');
      expect(diag.endpoints.length, 2);
      expect(diag.hasUsableEndpoint, isTrue);
      await resolver.dispose();
    });
  });

  group('probe scheduling', () {
    test('skips an open endpoint that is still cooling down', () async {
      final probe = _FakeProbe()
        ..replies['primary'] = const ProbeResult.fault('reset');
      final resolver = _resolver([
        _endpoint('primary', baseUrl: 'https://a.test'),
        _endpoint('backup', priority: 2, baseUrl: 'https://b.test'),
      ], probe);

      await resolver.initialize();
      await resolver.refreshHealth();
      await resolver.refreshHealth();
      probe.probed.clear();

      await resolver.refreshHealth();
      expect(probe.probed, isNot(contains('primary')));
      await resolver.dispose();
    });
  });
}
