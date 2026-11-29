import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mock_adapter.dart';
import '../support/sdk_harness.dart';

void main() {
  group('auth failure policy keepToken (default)', () {
    test('a 401 leaves the stored token in place', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply.raw('{"message":"请先登录"}', statusCode: 401),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter, token: 'tok');

      await expectLater(
        sdk.user.getInfo(),
        throwsA(
          isA<AuthException>().having(
            (error) => error.message,
            'message',
            '请先登录',
          ),
        ),
      );

      expect(sdk.accessToken, 'tok');
      expect(sdk.isAuthenticated, isTrue);
    });

    test('a 403 leaves the stored token in place', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply.raw('{"message":"无权限"}', statusCode: 403),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter, token: 'tok');

      await expectLater(sdk.user.getInfo(), throwsA(isA<AuthException>()));

      expect(sdk.accessToken, 'tok');
      expect(sdk.isAuthenticated, isTrue);
    });
  });

  group('auth failure policy clearToken', () {
    test('a 401 clears the token and broadcasts unauthenticated', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply.raw('{"message":"请先登录"}', statusCode: 401),
      ]);
      final sdk = await createAuthedTestSdk(
        adapter: adapter,
        token: 'tok',
        authFailurePolicy: AuthFailurePolicy.clearToken,
      );
      final states = <AuthState>[];
      final subscription = sdk.authStateStream.listen(states.add);

      await expectLater(sdk.user.getInfo(), throwsA(isA<AuthException>()));
      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();

      expect(sdk.accessToken, isNull);
      expect(sdk.isAuthenticated, isFalse);
      expect(states, <AuthState>[AuthState.unauthenticated]);
    });

    test('a 403 clears the token as well', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply.raw('{"message":"无权限"}', statusCode: 403),
      ]);
      final sdk = await createAuthedTestSdk(
        adapter: adapter,
        token: 'tok',
        authFailurePolicy: AuthFailurePolicy.clearToken,
      );

      await expectLater(sdk.user.getInfo(), throwsA(isA<AuthException>()));

      expect(sdk.accessToken, isNull);
      expect(sdk.isAuthenticated, isFalse);
    });

    test('a business failure never clears the token', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'fail',
          'message': '邮箱或密码错误',
        }),
      ]);
      final sdk = await createTestSdk(
        adapter: adapter,
        authFailurePolicy: AuthFailurePolicy.clearToken,
      );

      await expectLater(
        sdk.login(email: 'a@b.c', password: 'pw'),
        throwsA(isA<ApiException>()),
      );

      expect(sdk.isAuthenticated, isFalse, reason: 'nothing was stored yet');
      expect(sdk.accessToken, isNull);
    });

    test('an ApiException on a signed-in call keeps the token', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply.raw('{"message":"服务器开小差了"}', statusCode: 500),
      ]);
      final sdk = await createAuthedTestSdk(
        adapter: adapter,
        panelType: 'v2board',
        token: 'tok',
        authFailurePolicy: AuthFailurePolicy.clearToken,
      );

      await expectLater(sdk.user.getInfo(), throwsA(isA<ApiException>()));

      expect(sdk.accessToken, 'tok');
      expect(sdk.isAuthenticated, isTrue);
    });
  });
}
