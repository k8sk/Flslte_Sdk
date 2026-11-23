import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/mock_adapter.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  group('baseUrl validation', () {
    Future<void> expectConfigError({
      required String baseUrl,
      HttpConfig httpConfig = const HttpConfig(),
    }) => expectLater(
      FlslteSDK.initialize(
        baseUrl: baseUrl,
        panelType: 'xboard',
        httpConfig: httpConfig,
        tokenStore: MemoryTokenStore(),
      ),
      throwsA(isA<ConfigException>()),
    );

    test('rejects an empty baseUrl', () async {
      await expectConfigError(baseUrl: '   ');
    });

    test('rejects a baseUrl without a scheme', () async {
      await expectConfigError(baseUrl: 'panel.example.com');
    });

    test('rejects a baseUrl without a host', () async {
      await expectConfigError(baseUrl: 'https://');
    });

    test('rejects plaintext http unless opted in', () async {
      await expectConfigError(baseUrl: 'http://panel.test');
    });

    test('accepts plaintext http when opted in', () async {
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'http://panel.test',
        panelType: 'xboard',
        httpConfig: const HttpConfig(allowInsecureBaseUrl: true),
        tokenStore: MemoryTokenStore(),
      );
      expect(sdk.baseUrl, 'http://panel.test');
      await sdk.dispose();
    });

    test('accepts https', () async {
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        tokenStore: MemoryTokenStore(),
      );
      expect(sdk.baseUrl, 'https://panel.test');
      await sdk.dispose();
    });

    test('strips one trailing slash', () async {
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test/',
        panelType: 'xboard',
        tokenStore: MemoryTokenStore(),
      );
      expect(sdk.baseUrl, 'https://panel.test');
      await sdk.dispose();
    });
  });

  group('panelType validation', () {
    test('rejects an unsupported panel', () async {
      await expectLater(
        FlslteSDK.initialize(
          baseUrl: 'https://panel.test',
          panelType: 'clash',
          tokenStore: MemoryTokenStore(),
        ),
        throwsA(isA<ConfigException>()),
      );
    });

    test('accepts both names in any case', () async {
      for (final type in <String>['xboard', 'XBoard', 'v2board', 'V2Board']) {
        final sdk = await FlslteSDK.initialize(
          baseUrl: 'https://panel.test',
          panelType: type,
          tokenStore: MemoryTokenStore(),
        );
        expect(sdk.panelType, type.toLowerCase());
        await sdk.dispose();
      }
    });
  });

  group('language validation', () {
    test('rejects an unsupported language', () async {
      await expectLater(
        FlslteSDK.initialize(
          baseUrl: 'https://panel.test',
          panelType: 'xboard',
          language: 'xx-YY',
          tokenStore: MemoryTokenStore(),
        ),
        throwsA(isA<ConfigException>()),
      );
    });
  });

  group('token security reporting', () {
    test('memory mode reports memoryOnly', () async {
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        storageMode: TokenStorageMode.memory,
      );
      expect(sdk.tokenSecurity, TokenSecurity.memoryOnly);
      await sdk.dispose();
    });

    test('persistent mode reports plaintext', () async {
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        storageMode: TokenStorageMode.persistent,
      );
      expect(sdk.tokenSecurity, TokenSecurity.plaintext);
      await sdk.dispose();
    });
  });

  group('host dio adoption', () {
    test('leaves the host Dio baseUrl untouched', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{},
        }),
      ]);
      final hostDio = Dio(BaseOptions(baseUrl: 'https://host.example/api'))
        ..httpClientAdapter = adapter;

      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: hostDio),
        tokenStore: MemoryTokenStore(),
      );
      await sdk.appConfig.getPublicConfig();

      expect(hostDio.options.baseUrl, 'https://host.example/api');
      expect(
        adapter.requests.single.uri.toString(),
        'https://panel.test/api/v1/guest/comm/config',
      );
      await sdk.dispose();
    });

    test('leaves the host Dio response type untouched', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{},
        }),
      ]);
      final hostDio = Dio(BaseOptions(responseType: ResponseType.json))
        ..httpClientAdapter = adapter;

      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: hostDio),
        tokenStore: MemoryTokenStore(),
      );
      await sdk.appConfig.getPublicConfig();

      expect(hostDio.options.responseType, ResponseType.json);
      await sdk.dispose();
    });

    test('leaves the host Dio timeouts untouched', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{},
        }),
      ]);
      final hostDio = Dio(
        BaseOptions(connectTimeout: const Duration(seconds: 42)),
      )..httpClientAdapter = adapter;

      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: hostDio),
        tokenStore: MemoryTokenStore(),
      );
      await sdk.appConfig.getPublicConfig();

      expect(hostDio.options.connectTimeout, const Duration(seconds: 42));
      await sdk.dispose();
    });

    test('does not close the host Dio on dispose', () async {
      final hostDio = Dio()..httpClientAdapter = MockAdapter();

      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        httpConfig: HttpConfig(dio: hostDio),
        tokenStore: MemoryTokenStore(),
      );
      await sdk.dispose();

      expect(() => hostDio.options, returnsNormally);
    });

    test('still sends the SDK token and not the host Authorization', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{'email': 'a@b.c'},
        }),
      ]);
      final hostDio = Dio(
        BaseOptions(
          headers: <String, dynamic>{
            HttpConstants.headerAuthorization: 'Host stale-token',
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

      expect(
        adapter.requests.single.headers[HttpConstants.headerAuthorization],
        'Bearer sdk-token',
      );
      await sdk.dispose();
    });
  });

  group('sdk facade', () {
    test('exposes capabilities per panel', () async {
      final xboard = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        tokenStore: MemoryTokenStore(),
      );
      expect(xboard.capabilities.supportsDeposit, isFalse);
      expect(xboard.capabilities.noticePageSize, 5);
      await xboard.dispose();

      final v2board = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'v2board',
        tokenStore: MemoryTokenStore(),
      );
      expect(v2board.capabilities.supportsDeposit, isTrue);
      expect(v2board.capabilities.noticePageSize, isNull);
      await v2board.dispose();
    });

    test('dispose is safe to call twice', () async {
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        tokenStore: MemoryTokenStore(),
      );
      await sdk.dispose();
      await expectLater(sdk.dispose(), completes);
    });
  });
}
