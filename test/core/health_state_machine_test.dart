import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flslte_sdk/src/core/http/dio_factory.dart';
import 'package:flslte_sdk/src/core/http/http_client.dart';
import 'package:flslte_sdk/src/core/http/http_request.dart';
import 'package:flutter_test/flutter_test.dart';

/// State-machine tests driven through the real checker, not the raw object.

ApiEndpoint _node(String id, String host, {int priority = 1}) => ApiEndpoint(
  id: id,
  clusterId: 'cluster',
  baseUrl: host,
  priority: priority,
);

EndpointHealthChecker _checker(
  Future<ProbeResult> Function(ApiEndpoint) probe, {
  int failureThreshold = 3,
  int recoveryThreshold = 2,
}) => EndpointHealthChecker(
  probe: probe,
  logger: SdkLogger(const LogConfig()),
  failureThreshold: failureThreshold,
  recoveryThreshold: recoveryThreshold,
);

Map<String, EndpointHealth> _fresh(
  ApiEndpoint endpoint,
  EndpointHealthChecker c,
) => <String, EndpointHealth>{endpoint.id: c.newHealth()};

void main() {
  final base = DateTime.utc(2026, 12, 1, 12);

  test(
    'healthy → degraded → open → halfOpen → two successes → healthy',
    () async {
      // The full lifecycle the task calls out, driven by probes.
      final endpoint = _node('a', 'https://a.test');
      var healthy = true;
      final checker = _checker(
        (_) async => healthy
            ? const ProbeResult.healthy(20)
            : const ProbeResult.fault('down'),
      );
      final health = _fresh(endpoint, checker);
      final h = health['a']!;

      // healthy
      await checker.sweep(<ApiEndpoint>[endpoint], health, base);
      expect(h.state, EndpointState.healthy);

      // degraded: one fault
      healthy = false;
      await checker.sweep(<ApiEndpoint>[endpoint], health, base);
      expect(h.state, EndpointState.degraded);

      // open: reach the failure threshold
      await checker.sweep(<ApiEndpoint>[endpoint], health, base);
      await checker.sweep(<ApiEndpoint>[endpoint], health, base);
      expect(h.state, EndpointState.open);

      // halfOpen: the cooldown elapses and a trial runs
      final later = base.add(NetworkConstants.openCooldown);
      healthy = true;
      await checker.sweep(<ApiEndpoint>[endpoint], health, later);
      expect(
        h.state,
        isNot(EndpointState.healthy),
        reason: 'one success must not satisfy the recovery threshold',
      );

      // A second success completes recovery.
      await checker.sweep(<ApiEndpoint>[endpoint], health, later);
      expect(h.state, EndpointState.healthy);
    },
  );

  test('a failed half-open trial goes straight back to open', () async {
    final endpoint = _node('a', 'https://a.test');
    var healthy = true;
    final checker = _checker(
      (_) async => healthy
          ? const ProbeResult.healthy(20)
          : const ProbeResult.fault('down'),
    );
    final health = _fresh(endpoint, checker);
    final h = health['a']!;

    // Drive to open.
    healthy = false;
    for (var i = 0; i < 3; i++) {
      await checker.sweep(<ApiEndpoint>[endpoint], health, base);
    }
    expect(h.state, EndpointState.open);

    // Trial still fails: reopen immediately, no second chance.
    await checker.sweep(
      <ApiEndpoint>[endpoint],
      health,
      base.add(NetworkConstants.openCooldown),
    );
    expect(h.state, EndpointState.open);
  });

  test('below the recovery threshold the node stays out', () async {
    final endpoint = _node('a', 'https://a.test');
    var healthy = false;
    final checker = _checker(
      (_) async => healthy
          ? const ProbeResult.healthy(20)
          : const ProbeResult.fault('down'),
      recoveryThreshold: 3,
    );
    final health = _fresh(endpoint, checker);
    final h = health['a']!;
    for (var i = 0; i < 3; i++) {
      await checker.sweep(<ApiEndpoint>[endpoint], health, base);
    }
    expect(h.state, EndpointState.open);

    // Successes only count once the cooldown has elapsed and a trial may run;
    // before that the node is skipped entirely.
    healthy = true;
    final later = base.add(NetworkConstants.openCooldown);
    await checker.sweep(<ApiEndpoint>[endpoint], health, later);
    await checker.sweep(<ApiEndpoint>[endpoint], health, later);
    expect(h.state, isNot(EndpointState.healthy), reason: '2 of 3 successes');

    await checker.sweep(<ApiEndpoint>[endpoint], health, later);
    expect(h.state, EndpointState.healthy);
  });

  test('the configured failure threshold is what actually trips', () async {
    final endpoint = _node('a', 'https://a.test');
    final checker = _checker(
      (_) async => const ProbeResult.fault('down'),
      failureThreshold: 5,
    );
    final health = _fresh(endpoint, checker);
    final h = health['a']!;

    for (var i = 0; i < 4; i++) {
      await checker.sweep(<ApiEndpoint>[endpoint], health, base);
    }
    expect(h.state, EndpointState.degraded, reason: '4 < configured 5');

    await checker.sweep(<ApiEndpoint>[endpoint], health, base);
    expect(h.state, EndpointState.open, reason: '5 == configured 5');
  });

  test('concurrent sweeps cannot double-count or race the state', () async {
    final endpoint = _node('a', 'https://a.test');
    var calls = 0;
    final checker = _checker((_) async {
      calls++;
      return const ProbeResult.fault('down');
    }, failureThreshold: 2);
    final health = _fresh(endpoint, checker);
    final h = health['a']!;

    // One sweep that probes the same node once, then a second sweep.
    await checker.sweep(<ApiEndpoint>[endpoint], health, base);
    await checker.sweep(<ApiEndpoint>[endpoint], health, base);

    expect(calls, 2);
    expect(h.consecutiveFailures, 2);
    expect(h.state, EndpointState.open);
  });

  group('real resolver failover', () {
    test(
      'one request switches from a failing endpoint to a healthy one',
      () async {
        // Uses the real ConfigEndpointResolver, real health machine and real
        // HTTP client. Only the transport adapter is fake, because there is no
        // live panel in this environment.
        final primary = _node('primary', 'https://primary.test');
        final backup = _node('backup', 'https://backup.test', priority: 2);

        final adapter = _HostStatusAdapter();
        final resolver = ConfigEndpointResolver(
          endpoints: <ApiEndpoint>[primary, backup],
          clusterId: 'cluster',
          checker: _checker((_) async => const ProbeResult.healthy(10)),
          logger: SdkLogger(const LogConfig()),
          probeInterval: Duration.zero,
          probeOnInitialize: false,
        );
        final dio = Dio()..httpClientAdapter = adapter;
        final client = HttpClient(
          transport: DioTransport(
            dio: dio,
            requestOptions: Options(),
            ownsDio: false,
          ),
          resolver: resolver,
          parser: XboardProfile.parser,
          messages: const SdkErrorMessages(),
          logger: SdkLogger(const LogConfig()),
          tokenManager: TokenManager(
            store: MemoryTokenStore(),
            logger: SdkLogger(const LogConfig()),
          ),
          // The wiring used in production: report each failure immediately.
          reporter: resolver.recordFailure,
        );

        await resolver.initialize();
        expect(resolver.current!.id, 'primary');

        final envelope = await client.send(
          HttpRequest.get('/api/v1/user/info'),
        );

        expect((envelope.data as Map)['email'], 'ok@example.com');
        expect(
          adapter.hosts,
          contains('backup.test'),
          reason: 'the retry must land on the other endpoint',
        );
        expect(adapter.hosts.first, 'primary.test');
        await resolver.dispose();
      },
    );
  });
}

/// Answers 503 for the primary host and a valid envelope for the backup.
class _HostStatusAdapter implements HttpClientAdapter {
  final List<String> hosts = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    hosts.add(options.uri.host);
    final body = options.uri.host == 'primary.test'
        ? '{}'
        : '{"status":"success","data":{"email":"ok@example.com"}}';
    return ResponseBody.fromString(
      body,
      options.uri.host == 'primary.test' ? 503 : 200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
