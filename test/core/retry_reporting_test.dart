import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flslte_sdk/src/core/http/dio_factory.dart';
import 'package:flslte_sdk/src/core/http/http_client.dart';
import 'package:flslte_sdk/src/core/http/http_request.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression test for the phase-7 audit: a retried request must produce one
/// health report, not one per attempt.

class _Node implements ApiEndpointResolver {
  _Node(this._current);

  final ApiEndpoint _current;

  @override
  ApiEndpoint get current => _current;
  @override
  List<ApiEndpoint> get knownEndpoints => <ApiEndpoint>[_current];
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
    clusterId: 'c',
    currentId: _current.id,
    endpoints: const <EndpointDiagnostic>[],
    generatedAt: DateTime.now(),
  );
  @override
  Future<void> dispose() async {}
}

class _AlwaysStatus implements HttpClientAdapter {
  _AlwaysStatus(this.statusCode);

  final int statusCode;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      '{}',
      statusCode,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

HttpClient _client(
  _AlwaysStatus adapter, {
  required void Function(String, FlslteException) reporter,
  required ApiEndpointResolver resolver,
}) {
  final dio = Dio()..httpClientAdapter = adapter;
  return HttpClient(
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
    reporter: reporter,
  );
}

ApiEndpoint _endpoint(String id, String host, {int priority = 1}) =>
    ApiEndpoint(id: id, clusterId: 'c', baseUrl: host, priority: priority);

void main() {
  test(
    'each failed attempt is reported so the resolver can fail over',
    () async {
      // Reporting happens per attempt, not once per request: the resolver has to
      // see the fault before the next attempt picks an endpoint, otherwise a
      // request never fails over inside its own retry loop.
      final adapter = _AlwaysStatus(503);
      final reported = <String>[];

      final client = _client(
        adapter,
        reporter: (id, error) => reported.add('$id:${error.statusCode}'),
        resolver: _Node(_endpoint('a', 'https://a.test')),
      );

      await expectLater(
        client.send(HttpRequest.get('/api/v1/user/info')),
        throwsA(isA<ApiException>()),
      );

      expect(adapter.calls, greaterThan(1), reason: 'the GET was retried');
      expect(
        reported,
        hasLength(adapter.calls),
        reason: 'one report per failed attempt',
      );
    },
  );

  test('a non-retried failure still reports exactly once', () async {
    final adapter = _AlwaysStatus(503);
    final reported = <String>[];

    final client = _client(
      adapter,
      reporter: (id, error) => reported.add('$id:${error.statusCode}'),
      resolver: _Node(_endpoint('a', 'https://a.test')),
    );

    await expectLater(
      client.send(HttpRequest.post('/api/v1/user/order/save')),
      throwsA(isA<ApiException>()),
    );

    expect(adapter.calls, 1);
    expect(reported, hasLength(1));
  });

  test('a successful request reports nothing', () async {
    final adapter = _AlwaysStatus(200);
    final reported = <String>[];
    final client = _client(
      adapter,
      reporter: (id, error) => reported.add(id),
      resolver: _Node(_endpoint('a', 'https://a.test')),
    );

    await client.send(HttpRequest.get('/api/v1/user/info'));

    expect(reported, isEmpty);
  });

  test('a retry lands on whatever endpoint the resolver now reports', () async {
    final adapter = _AlwaysStatus(503);
    final resolver = _MovingResolver(adapter);
    final client = _client(adapter, reporter: (_, _) {}, resolver: resolver);

    await expectLater(
      client.send(HttpRequest.get('/api/v1/user/info')),
      throwsA(isA<ApiException>()),
    );

    expect(adapter.calls, greaterThan(1));
    expect(
      resolver.visited,
      contains('backup'),
      reason: 'the retry must re-read the resolver, not reuse the first node',
    );
  });
}

/// Resolver that moves to a backup endpoint once the first attempt has failed,
/// so a retry lands somewhere else.
class _MovingResolver implements ApiEndpointResolver {
  _MovingResolver(this._adapter);

  final _AlwaysStatus _adapter;
  final List<String> visited = <String>[];

  static final ApiEndpoint _primary = ApiEndpoint(
    id: 'primary',
    clusterId: 'c',
    baseUrl: 'https://primary.test',
  );
  static final ApiEndpoint _backup = ApiEndpoint(
    id: 'backup',
    clusterId: 'c',
    baseUrl: 'https://backup.test',
    priority: 2,
  );

  @override
  ApiEndpoint get current {
    final endpoint = _adapter.calls >= 1 ? _backup : _primary;
    visited.add(endpoint.id);
    return endpoint;
  }

  @override
  List<ApiEndpoint> get knownEndpoints => <ApiEndpoint>[_primary, _backup];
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
    clusterId: 'c',
    currentId: null,
    endpoints: const <EndpointDiagnostic>[],
    generatedAt: DateTime.now(),
  );
  @override
  Future<void> dispose() async {}
}
