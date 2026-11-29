import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flslte_sdk/src/core/http/interceptors/auth_interceptor.dart';
import 'package:flslte_sdk/src/core/http/interceptors/body_interceptor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mock_adapter.dart';

/// The interceptors the SDK installs on one instance with logging off.
final _sdkSet = <Type>{AuthInterceptor, BodyInterceptor};

bool _sdkInstalled(Dio dio) => dio.interceptors.any(
  (interceptor) => _sdkSet.contains(interceptor.runtimeType),
);

void main() {
  group('host dio interceptor lifecycle', () {
    test('dispose restores the interceptor list exactly', () async {
      final adapter = MockAdapter();
      final hostDio = Dio()..httpClientAdapter = adapter;
      const hostInterceptor = Interceptor();
      hostDio.interceptors.add(hostInterceptor);
      final before = hostDio.interceptors.toList(growable: false);

      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: hostDio),
        tokenStore: MemoryTokenStore(),
      );
      expect(_sdkInstalled(hostDio), isTrue);
      expect(hostDio.interceptors.length, before.length + 2);

      await sdk.dispose();

      expect(hostDio.interceptors, before);
      expect(_sdkInstalled(hostDio), isFalse);
    });

    test(
      're-initialising on the same dio does not stack interceptors',
      () async {
        final adapter = MockAdapter();
        final hostDio = Dio()..httpClientAdapter = adapter;
        hostDio.interceptors.add(const Interceptor());
        final before = hostDio.interceptors.length;

        final first = await FlslteSDK.initialize(
          baseUrl: 'https://panel.test',
          panelType: 'xboard',
          httpConfig: HttpConfig(dio: hostDio),
          tokenStore: MemoryTokenStore(),
        );
        expect(hostDio.interceptors.length, before + 2);
        final second = await FlslteSDK.initialize(
          baseUrl: 'https://panel.test',
          panelType: 'xboard',
          httpConfig: HttpConfig(dio: hostDio),
          tokenStore: MemoryTokenStore(),
        );
        // host + exactly one SDK set (auth + body; logging off): the stale
        // set from the first instance was replaced, not stacked on
        expect(hostDio.interceptors.length, before + 2);

        await first.dispose();
        await second.dispose();
        expect(hostDio.interceptors.length, before);
        expect(_sdkInstalled(hostDio), isFalse);
      },
    );

    test('a host request keeps its own Authorization header', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{'email': 'a@b.c'},
        }),
        MockReply.json(<String, dynamic>{'host': true}),
      ]);
      final hostDio = Dio(
        BaseOptions(
          headers: <String, dynamic>{
            HttpConstants.headerAuthorization: 'Host own-credential',
          },
        ),
      )..httpClientAdapter = adapter;

      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: hostDio),
        tokenStore: MemoryTokenStore(),
      );
      await sdk.adoptAccessToken('sdk-token');
      await sdk.user.getInfo();
      await hostDio.get<dynamic>('https://other.example/api');

      expect(adapter.requests, hasLength(2));
      expect(
        adapter.requests[0].headers[HttpConstants.headerAuthorization],
        'Bearer sdk-token',
        reason: 'the panel request carries the panel token',
      );
      expect(
        adapter.requests[1].headers[HttpConstants.headerAuthorization],
        'Host own-credential',
        reason: 'a request outside the panel origin passes through untouched',
      );
      await sdk.dispose();
    });

    test('the SDK does not close a host dio on dispose', () async {
      final hostDio = Dio()..httpClientAdapter = MockAdapter();
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: hostDio),
        tokenStore: MemoryTokenStore(),
      );

      await sdk.dispose();

      expect(_sdkInstalled(hostDio), isFalse);
      expect(() => hostDio.get<dynamic>, returnsNormally);
    });
  });
}
