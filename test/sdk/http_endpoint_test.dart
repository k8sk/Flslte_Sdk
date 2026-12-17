import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mock_adapter.dart';
import '../support/sdk_harness.dart';

/// A resolver whose current endpoint the test changes by hand.
class _SwitchableResolver implements ApiEndpointResolver {
  _SwitchableResolver(this._current, {List<ApiEndpoint>? cluster})
    : _cluster = cluster ?? <ApiEndpoint>[_current];

  ApiEndpoint _current;
  final List<ApiEndpoint> _cluster;

  @override
  ApiEndpoint get current => _current;

  @override
  List<ApiEndpoint> get knownEndpoints => _cluster;

  void moveTo(ApiEndpoint endpoint) => _current = endpoint;

  @override
  Stream<ApiEndpoint> get currentStream => const Stream<ApiEndpoint>.empty();

  @override
  Future<void> initialize() async {}

  @override
  Future<void> refreshHealth() async {}

  @override
  Future<void> forceFailover() async {}
  @override
  void reportFailure(String endpointId, FlslteException error) {}

  @override
  Future<EndpointDiagnostics> diagnostics() async => EndpointDiagnostics(
    clusterId: _current.clusterId,
    currentId: _current.id,
    generatedAt: DateTime.now(),
    endpoints: const <EndpointDiagnostic>[],
  );

  @override
  Future<void> dispose() async {}
}

ApiEndpoint _endpoint(String id, String baseUrl) =>
    ApiEndpoint(id: id, clusterId: 'cluster', baseUrl: baseUrl);

MockReply _infoReply({String email = 'a@b.c'}) =>
    MockReply.json(<String, dynamic>{
      'status': 'success',
      'data': <String, dynamic>{'email': email},
    });

void main() {
  group('origin isolation', () {
    test('a look-alike host never receives the panel token', () async {
      final adapter = MockAdapter(<MockReply>[_infoReply()]);
      final dio = Dio()..httpClientAdapter = adapter;
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: dio),
        tokenStore: MemoryTokenStore(),
      );
      await sdk.adoptAccessToken('secret-token');

      // A host request to a domain that merely shares the panel's prefix.
      await dio.get<dynamic>('https://panel.test.evil.com/api/v1/user/info');

      expect(adapter.requests, hasLength(1));
      expect(
        adapter.requests.single.headers[HttpConstants.headerAuthorization],
        isNull,
        reason: 'the token must not travel to panel.test.evil.com',
      );
      await sdk.dispose();
    });

    test('a different port is not treated as the panel', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{}),
      ]);
      final dio = Dio()..httpClientAdapter = adapter;
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: dio),
        tokenStore: MemoryTokenStore(),
      );
      await sdk.adoptAccessToken('secret-token');

      await dio.get<dynamic>('https://panel.test:8443/api/v1/user/info');

      expect(
        adapter.requests.single.headers[HttpConstants.headerAuthorization],
        isNull,
      );
      await sdk.dispose();
    });

    test('the real panel host does receive the token', () async {
      final adapter = MockAdapter(<MockReply>[_infoReply()]);
      final dio = Dio()..httpClientAdapter = adapter;
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: dio),
        tokenStore: MemoryTokenStore(),
      );
      await sdk.adoptAccessToken('secret-token');
      await sdk.user.getInfo();

      expect(
        adapter.requests.single.headers[HttpConstants.headerAuthorization],
        'Bearer secret-token',
      );
      await sdk.dispose();
    });
  });

  group('endpoint resolution', () {
    test('the request goes to the resolver endpoint, not baseUrl', () async {
      final adapter = MockAdapter(<MockReply>[_infoReply()]);
      final resolver = _SwitchableResolver(
        _endpoint('backup', 'https://backup.test'),
      );
      final sdk = await createTestSdk(
        adapter: adapter,
        baseUrl: 'https://primary.test',
        endpointResolver: resolver,
      );
      await sdk.adoptAccessToken('t');
      await sdk.user.getInfo();

      expect(adapter.requests.single.uri.host, 'backup.test');
      await sdk.dispose();
    });

    test('switching the endpoint moves later requests', () async {
      final adapter = MockAdapter(<MockReply>[_infoReply(), _infoReply()]);
      final primary = _endpoint('primary', 'https://primary.test');
      final backup = _endpoint('backup', 'https://backup.test');
      final resolver = _SwitchableResolver(
        primary,
        cluster: <ApiEndpoint>[primary, backup],
      );
      final sdk = await createTestSdk(
        adapter: adapter,
        endpointResolver: resolver,
      );
      await sdk.adoptAccessToken('t');

      await sdk.user.getInfo();
      resolver.moveTo(backup);
      await sdk.user.getInfo();

      expect(adapter.requests[0].uri.host, 'primary.test');
      expect(adapter.requests[1].uri.host, 'backup.test');
      expect(
        adapter.requests[1].headers[HttpConstants.headerAuthorization],
        'Bearer t',
        reason: 'a declared cluster node receives the token',
      );
      await sdk.dispose();
    });

    test('a resolver may not switch to an undeclared origin', () async {
      final adapter = MockAdapter(<MockReply>[_infoReply(), _infoReply()]);
      final primary = _endpoint('primary', 'https://primary.test');
      final rogue = _endpoint('rogue', 'https://rogue.test');
      // The cluster declares only the primary, but the resolver moves to a
      // host that was never authorised.
      final resolver = _SwitchableResolver(primary);
      final sdk = await createTestSdk(
        adapter: adapter,
        endpointResolver: resolver,
      );
      await sdk.adoptAccessToken('t');

      await sdk.user.getInfo();
      resolver.moveTo(rogue);
      // The call fails loudly: no token is attached, and the response body is
      // not decoded either, so the untrusted reply never masquerades as data.
      await expectLater(sdk.user.getInfo(), throwsA(isA<EnvelopeException>()));

      expect(
        adapter.requests[1].headers[HttpConstants.headerAuthorization],
        isNull,
        reason: 'an unauthorised origin must never receive the token',
      );
      await sdk.dispose();
    });

    test('diagnostics come from the resolver', () async {
      final resolver = _SwitchableResolver(
        _endpoint('primary', 'https://primary.test'),
      );
      final sdk = await createTestSdk(
        adapter: MockAdapter(),
        endpointResolver: resolver,
      );
      final diagnostics = await sdk.endpointDiagnostics();
      expect(diagnostics.currentId, 'primary');
      await sdk.dispose();
    });
  });

  group('retry behaviour', () {
    test('a safe GET is retried after a gateway fault', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply('{}', statusCode: 503),
        _infoReply(),
      ]);
      final sdk = await createTestSdk(adapter: adapter);
      await sdk.adoptAccessToken('t');

      final info = await sdk.user.getInfo();

      expect(info.email, 'a@b.c');
      expect(
        adapter.requests,
        hasLength(2),
        reason: 'the read was retried once after the 503',
      );
      await sdk.dispose();
    });

    test('a non-idempotent POST is never resent', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply('{}', statusCode: 503),
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': 'trade-1',
        }),
      ]);
      final sdk = await createTestSdk(adapter: adapter);
      await sdk.adoptAccessToken('t');

      await expectLater(
        sdk.order.createOrder(planId: 1, period: OrderPeriod.monthly),
        throwsA(isA<ApiException>()),
      );
      expect(
        adapter.requests,
        hasLength(1),
        reason: 'creating an order must not be replayed',
      );
      await sdk.dispose();
    });

    test('checkout is never resent', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply('{}', statusCode: 502),
        MockReply.json(<String, dynamic>{'type': 0, 'data': null}),
      ]);
      final sdk = await createTestSdk(adapter: adapter);
      await sdk.adoptAccessToken('t');

      await expectLater(
        sdk.order.checkout(tradeNo: 'trade-1'),
        throwsA(isA<ApiException>()),
      );
      expect(adapter.requests, hasLength(1));
      await sdk.dispose();
    });

    test('a business 500 is not retried', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'message': 'bad coupon'}),
      ]);
      final sdk = await createTestSdk(adapter: adapter, panelType: 'v2board');
      await sdk.adoptAccessToken('t');

      await expectLater(sdk.user.getInfo(), throwsA(isA<ApiException>()));
      expect(
        adapter.requests,
        hasLength(1),
        reason: 'a 500 carrying a business error is not an endpoint fault',
      );
      await sdk.dispose();
    });
  });
}
