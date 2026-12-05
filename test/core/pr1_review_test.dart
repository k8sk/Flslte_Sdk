import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regressions found while reviewing the PR #1 fixes.

ApiEndpoint _node(String id, String base, {int priority = 1}) =>
    ApiEndpoint(id: id, clusterId: 'c', baseUrl: base, priority: priority);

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

void main() {
  group('a throwing probe', () {
    test('does not abort the sweep or strand the node', () async {
      // The probe is host code; a non-timeout throw used to escape sweep(),
      // leaving every node in the batch stuck in `checking`.
      final endpoint = _node('a', 'https://a.test');
      final checker = _checker((_) async => throw StateError('boom'));
      final health = <String, EndpointHealth>{'a': checker.newHealth()};

      await checker.sweep(<ApiEndpoint>[endpoint], health, DateTime.now());

      expect(health['a']!.state, isNot(EndpointState.checking));
      expect(health['a']!.state, EndpointState.degraded);
    });

    test('counts as a failure toward the threshold', () async {
      final endpoint = _node('a', 'https://a.test');
      final checker = _checker(
        (_) async => throw StateError('boom'),
        failureThreshold: 2,
      );
      final health = <String, EndpointHealth>{'a': checker.newHealth()};

      await checker.sweep(<ApiEndpoint>[endpoint], health, DateTime.now());
      await checker.sweep(<ApiEndpoint>[endpoint], health, DateTime.now());

      expect(health['a']!.state, EndpointState.open);
    });
  });

  group('legacy plaintext opt-in', () {
    test('allowInsecureBaseUrl reaches the transport policy', () async {
      // Regression: the policy was never wired from SdkConfig, so a host
      // deliberately running against a local plaintext panel was refused.
      final adapter = _RecordingAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'http://localhost:8080',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: dio, allowInsecureBaseUrl: true),
        tokenStore: MemoryTokenStore(),
      );
      await sdk.adoptAccessToken('t');

      final info = await sdk.user.getInfo();

      expect(info.email, 'a@b.c');
      expect(adapter.hosts, <String>['localhost']);
      await sdk.dispose();
    });

    test(
      'without the opt-in an http baseUrl is rejected at start-up',
      () async {
        // Two independent gates: SdkConfig refuses the address when the flag is
        // off, and the transport policy refuses the request even if a caller
        // slips past it. This checks the first one.
        final adapter = _RecordingAdapter();
        final dio = Dio()..httpClientAdapter = adapter;

        await expectLater(
          FlslteSDK.initialize(
            baseUrl: 'http://localhost:8080',
            panelType: 'xboard',
            httpConfig: HttpConfig(dio: dio),
            tokenStore: MemoryTokenStore(),
          ),
          throwsA(isA<ConfigException>()),
        );
        expect(adapter.hosts, isEmpty, reason: 'nothing reached the wire');
      },
    );
  });

  group('retry-driven failover', () {
    test(
      'retrying asks the resolver to move before reusing a failed node',
      () async {
        final primary = _node('primary', 'https://primary.test');
        final backup = _node('backup', 'https://backup.test', priority: 2);
        final resolver = ConfigEndpointResolver(
          endpoints: <ApiEndpoint>[primary, backup],
          clusterId: 'c',
          checker: _checker((_) async => const ProbeResult.healthy(1)),
          logger: SdkLogger(const LogConfig()),
          probeInterval: Duration.zero,
          probeOnInitialize: false,
        );
        await resolver.initialize();
        expect(resolver.current!.id, 'primary');

        // The HTTP client's retry path calls forceFailover when the current node
        // has already been tried; drive that call directly here.
        await resolver.forceFailover();

        expect(resolver.current!.id, 'backup');
        await resolver.dispose();
      },
    );

    test('forceFailover moves traffic without recording a failure', () async {
      // Regression: it used to forceOpen the current node, so one reported
      // failure counted twice and a single fault opened a node whose
      // configured threshold was three.
      final primary = _node('primary', 'https://primary.test');
      final backup = _node('backup', 'https://backup.test', priority: 2);
      final resolver = ConfigEndpointResolver(
        endpoints: <ApiEndpoint>[primary, backup],
        clusterId: 'c',
        checker: _checker((_) async => const ProbeResult.healthy(1)),
        logger: SdkLogger(const LogConfig()),
        probeInterval: Duration.zero,
        probeOnInitialize: false,
      );
      await resolver.initialize();

      await resolver.forceFailover();

      final diagnostics = await resolver.diagnostics();
      final primaryHealth = diagnostics.endpoints.firstWhere(
        (e) => e.id == 'primary',
      );
      expect(resolver.current!.id, 'backup');
      expect(primaryHealth.consecutiveFailures, 0);
      expect(primaryHealth.state, isNot(EndpointState.open));
      await resolver.dispose();
    });

    test(
      'a single fault does not open a node with a threshold of three',
      () async {
        final primary = _node('primary', 'https://primary.test');
        final backup = _node('backup', 'https://backup.test', priority: 2);
        final resolver = ConfigEndpointResolver(
          endpoints: <ApiEndpoint>[primary, backup],
          clusterId: 'c',
          checker: _checker((_) async => const ProbeResult.healthy(1)),
          logger: SdkLogger(const LogConfig()),
          probeInterval: Duration.zero,
          probeOnInitialize: false,
        );
        await resolver.initialize();

        resolver.recordFailure('primary', const NetworkException('once'));
        await resolver.forceFailover();

        final diagnostics = await resolver.diagnostics();
        final primaryHealth = diagnostics.endpoints.firstWhere(
          (e) => e.id == 'primary',
        );
        expect(primaryHealth.consecutiveFailures, 1);
        expect(primaryHealth.state, EndpointState.degraded);
        await resolver.dispose();
      },
    );

    test('with no alternative endpoint the current one is kept', () async {
      final only = _node('only', 'https://only.test');
      final resolver = ConfigEndpointResolver(
        endpoints: <ApiEndpoint>[only],
        clusterId: 'c',
        checker: _checker((_) async => const ProbeResult.healthy(1)),
        logger: SdkLogger(const LogConfig()),
        probeInterval: Duration.zero,
        probeOnInitialize: false,
      );
      await resolver.initialize();

      await resolver.forceFailover();

      expect(resolver.current!.id, 'only');
      await resolver.dispose();
    });
  });

  group('transport policy is not an endpoint fault', () {
    test('a refused request leaves endpoint health untouched', () async {
      final endpoint = _node('a', 'https://a.test');
      final resolver = ConfigEndpointResolver(
        endpoints: <ApiEndpoint>[endpoint],
        clusterId: 'c',
        checker: _checker((_) async => const ProbeResult.healthy(1)),
        logger: SdkLogger(const LogConfig()),
        probeInterval: Duration.zero,
        probeOnInitialize: false,
      );
      await resolver.initialize();

      expect(
        TransportClassifier.classify(const TransportPolicyException('refused')),
        ProbeVerdict.neutral,
      );
      resolver.recordFailure('a', const TransportPolicyException('refused'));

      final diagnostics = await resolver.diagnostics();
      expect(diagnostics.endpoints.single.consecutiveFailures, 0);
      await resolver.dispose();
    });
  });
}

/// Answers every request with a valid envelope and records the host.
class _RecordingAdapter implements HttpClientAdapter {
  final List<String> hosts = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    hosts.add(options.uri.host);
    return ResponseBody.fromString(
      '{"status":"success","data":{"email":"a@b.c"}}',
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
