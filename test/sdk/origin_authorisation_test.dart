import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression tests for defects found in the phase-7 audit.

/// A resolver that authorises nothing.
class _EmptyResolver implements ApiEndpointResolver {
  @override
  ApiEndpoint? get current => null;
  @override
  List<ApiEndpoint> get knownEndpoints => const <ApiEndpoint>[];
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
    clusterId: 'empty',
    currentId: null,
    endpoints: const <EndpointDiagnostic>[],
    generatedAt: DateTime.now(),
  );
  @override
  Future<void> dispose() async {}
}

class _OkAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{}',
    200,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

class _AuthSpy extends Interceptor {
  _AuthSpy(this.seen);

  final List<Object?> seen;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    seen.add(options.headers[HttpConstants.headerAuthorization]);
    handler.next(options);
  }
}

void main() {
  test(
    'a resolver authorising no origin does not strip host credentials',
    () async {
      // Regression: an empty authorised-origin set used to be returned as
      // `null`, which the interceptors read as "act on every request" and
      // therefore delete the host's own Authorization header from unrelated
      // traffic on a shared Dio.
      final hostDio = Dio()
        ..options = BaseOptions(
          headers: <String, dynamic>{
            HttpConstants.headerAuthorization: 'Host-Own-Credential',
          },
        )
        ..httpClientAdapter = _OkAdapter();

      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: hostDio),
        tokenStore: MemoryTokenStore(),
        endpointResolver: _EmptyResolver(),
      );

      final seen = <Object?>[];
      hostDio.interceptors.add(_AuthSpy(seen));
      await hostDio.get<dynamic>('https://unrelated.example/data');

      expect(
        seen.single,
        'Host-Own-Credential',
        reason: 'the SDK authorises nothing, so it must touch nothing',
      );
      await sdk.dispose();
    },
  );

  test('a normal host request still keeps its own credential', () async {
    // The same guarantee when the SDK does authorise a panel origin.
    final hostDio = Dio()
      ..options = BaseOptions(
        headers: <String, dynamic>{
          HttpConstants.headerAuthorization: 'Host-Own-Credential',
        },
      )
      ..httpClientAdapter = _OkAdapter();

    final sdk = await FlslteSDK.initialize(
      baseUrl: 'https://panel.test',
      panelType: 'xboard',
      httpConfig: HttpConfig(dio: hostDio),
      tokenStore: MemoryTokenStore(),
    );

    final seen = <Object?>[];
    hostDio.interceptors.add(_AuthSpy(seen));
    await hostDio.get<dynamic>('https://other.example/data');

    expect(seen.single, 'Host-Own-Credential');
    await sdk.dispose();
  });
}
