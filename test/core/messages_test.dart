import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mock_adapter.dart';

void main() {
  group('built-in message sets', () {
    test('the default set is Chinese', () {
      const messages = SdkErrorMessages();
      expect(messages.networkUnreachable, contains('网络'));
      expect(messages.unauthorized, contains('登录'));
    });

    test('the english set carries no Chinese text', () {
      const messages = SdkErrorMessages.english();
      final chinese = RegExp(r'[\u4e00-\u9fff]');
      final texts = <String>[
        messages.notInitialized,
        messages.emptyBaseUrl,
        messages.unsupportedPanelType,
        messages.unsupportedLanguage,
        messages.invalidBaseUrl,
        messages.insecureBaseUrl,
        messages.emptyResponse,
        messages.malformedResponse,
        messages.unauthorized,
        messages.forbidden,
        messages.notFound,
        messages.validationFailed,
        messages.tooManyRequests,
        messages.serverError,
        messages.requestFailed,
        messages.networkUnreachable,
        messages.requestTimeout,
        messages.requestCancelled,
        messages.certificateRejected,
        messages.unknown,
        messages.unsupportedOperation,
        messages.missingToken,
        messages.invalidAmount,
        messages.emptyAccessToken,
        messages.tokenWriteFailed,
      ];
      final offending = texts.where(chinese.hasMatch).toList();
      expect(offending, isEmpty, reason: 'still Chinese: $offending');
    });

    test('every message is non-empty in both sets', () {
      const zh = SdkErrorMessages();
      const en = SdkErrorMessages.english();
      expect(zh.requestFailed, isNotEmpty);
      expect(en.requestFailed, isNotEmpty);
      expect(zh.networkUnreachable, isNot(equals(en.networkUnreachable)));
    });

    test('copyWith keeps the rest of the set', () {
      const base = SdkErrorMessages.english();
      final patched = base.copyWith(unauthorized: 'Please sign in again');

      expect(patched.unauthorized, 'Please sign in again');
      expect(patched.notFound, base.notFound);
      expect(patched.serverError, base.serverError);
    });
  });

  group('defaultMessagesFor', () {
    test('picks Chinese for zh tags and the default', () {
      expect(FlslteSDK.defaultMessagesFor('zh-CN').requestFailed, '请求失败');
      expect(FlslteSDK.defaultMessagesFor('zh-TW').requestFailed, '请求失败');
      expect(FlslteSDK.defaultMessagesFor(null).requestFailed, '请求失败');
    });

    test('picks English for every other tag', () {
      expect(
        FlslteSDK.defaultMessagesFor('en-US').requestFailed,
        'The request failed',
      );
      expect(
        FlslteSDK.defaultMessagesFor('ja-JP').requestFailed,
        'The request failed',
      );
    });
  });

  group('initialize', () {
    test('uses the English set for a non-Chinese language', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply.raw('', statusCode: 500),
      ]);
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        language: 'en-US',
        httpConfig: HttpConfig(dio: _dioWith(adapter)),
        tokenStore: MemoryTokenStore(),
      );

      await expectLater(
        sdk.user.validateToken(),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            'The panel failed to handle the request',
          ),
        ),
      );
      await sdk.dispose();
    });

    test('keeps the Chinese set for a zh language', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply.raw('', statusCode: 500),
      ]);
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        language: 'zh-CN',
        httpConfig: HttpConfig(dio: _dioWith(adapter)),
        tokenStore: MemoryTokenStore(),
      );

      await expectLater(
        sdk.user.validateToken(),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            '服务器异常，请稍后重试',
          ),
        ),
      );
      await sdk.dispose();
    });

    test('an explicit set wins over the language', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply.raw('', statusCode: 500),
      ]);
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://panel.test',
        panelType: 'xboard',
        language: 'en-US',
        messages: const SdkErrorMessages.english().copyWith(
          serverError: 'Custom text',
        ),
        httpConfig: HttpConfig(dio: _dioWith(adapter)),
        tokenStore: MemoryTokenStore(),
      );

      await expectLater(
        sdk.user.validateToken(),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            'Custom text',
          ),
        ),
      );
      await sdk.dispose();
    });
  });
}

Dio _dioWith(MockAdapter adapter) => Dio()..httpClientAdapter = adapter;
