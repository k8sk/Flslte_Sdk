import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

/// An adapter that answers every request with one canned JSON body.
class _AlwaysOk implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{"status":"success","data":{"email":"a@b.c"}}',
    200,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  test('the legacy single-baseUrl entry point still works', () async {
    final dio = Dio()..httpClientAdapter = _AlwaysOk();
    final sdk = await FlslteSDK.initialize(
      baseUrl: 'https://panel.test',
      panelType: 'xboard',
      httpConfig: HttpConfig(dio: dio),
      tokenStore: MemoryTokenStore(),
    );

    await sdk.adoptAccessToken('t');
    final info = await sdk.user.getInfo();
    final diagnostics = await sdk.endpointDiagnostics();

    expect(info.email, 'a@b.c');
    expect(sdk.baseUrl, 'https://panel.test');
    expect(diagnostics.currentId, 'fixed');
    expect(diagnostics.hasUsableEndpoint, isTrue);
    await sdk.dispose();
  });
}
