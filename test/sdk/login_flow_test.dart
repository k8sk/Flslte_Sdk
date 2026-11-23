import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mock_adapter.dart';
import '../support/sdk_harness.dart';

void main() {
  group('login', () {
    test('posts credentials to the xboard path and stores auth_data', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{
            'token': 'subscription-secret',
            'auth_data': 'access-secret',
            'is_admin': 0,
          },
        }),
      ]);
      final sdk = await createTestSdk(adapter: adapter);

      final result = await sdk.login(email: ' a@b.c ', password: 'pw');

      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/api/v1/passport/auth/login');
      expect(request.jsonBody, <String, dynamic>{
        'email': 'a@b.c',
        'password': 'pw',
      });
      expect(result.accessToken, 'access-secret');
      expect(result.subscriptionToken, 'subscription-secret');
      expect(sdk.isAuthenticated, isTrue);
      expect(sdk.accessToken, 'access-secret');
    });

    test('never sends the subscription token as the access token', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{
            'token': 'subscription-secret',
            'auth_data': 'access-secret',
          },
        }),
      ]);
      final sdk = await createTestSdk(adapter: adapter);
      await sdk.login(email: 'a@b.c', password: 'pw');
      adapter.enqueue(
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{'email': 'a@b.c'},
        }),
      );

      await sdk.user.getInfo();

      final authorization =
          adapter.requests.last.headers[HttpConstants.headerAuthorization];
      expect(authorization, 'Bearer access-secret');
    });

    test('uses the v2board path and header style', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'data': <String, dynamic>{'token': 'sub', 'auth_data': 'access'},
        }),
      ]);
      final sdk = await createTestSdk(adapter: adapter, panelType: 'v2board');

      await sdk.login(email: 'a@b.c', password: 'pw');

      expect(adapter.requests.single.path, '/api/v1/passport/auth/login');
      expect(sdk.panelType, 'v2board');
    });
  });

  group('authenticated requests', () {
    test('xboard sends a bearer header', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{'email': 'a@b.c'},
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter, token: 'tok');

      await sdk.user.getInfo();

      expect(
        adapter.requests.single.headers[HttpConstants.headerAuthorization],
        'Bearer tok',
      );
    });

    test('v2board sends the raw token', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'data': <String, dynamic>{'email': 'a@b.c'},
        }),
      ]);
      final sdk = await createAuthedTestSdk(
        adapter: adapter,
        panelType: 'v2board',
        token: 'tok',
      );

      await sdk.user.getInfo();

      expect(
        adapter.requests.single.headers[HttpConstants.headerAuthorization],
        'tok',
      );
    });

    test('a public path never carries the token', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{'is_email_verify': 0, 'tos_url': ''},
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter, token: 'tok');

      await sdk.appConfig.getPublicConfig();

      final authorization =
          adapter.requests.single.headers[HttpConstants.headerAuthorization];
      expect(
        authorization,
        isNull,
        reason: 'headers were ${adapter.requests.single.headers}',
      );
    });
  });

  group('content language', () {
    test('is sent when configured', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{},
        }),
      ]);
      final sdk = await createTestSdk(adapter: adapter, language: 'en-US');

      await sdk.appConfig.getPublicConfig();

      expect(
        adapter.requests.single.headers[AppConstants.languageHeader],
        'en-US',
      );
    });

    test('is absent when no language is configured', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{},
        }),
      ]);
      final sdk = await createTestSdk(adapter: adapter);

      await sdk.appConfig.getPublicConfig();

      expect(
        adapter.requests.single.headers.containsKey(
          AppConstants.languageHeader,
        ),
        isFalse,
      );
    });
  });

  group('failures', () {
    test(
      'a business failure raises ApiException with the panel message',
      () async {
        final adapter = MockAdapter(<MockReply>[
          MockReply.json(<String, dynamic>{
            'status': 'fail',
            'message': '邮箱或密码错误',
          }),
        ]);
        final sdk = await createTestSdk(adapter: adapter);

        await expectLater(
          sdk.login(email: 'a@b.c', password: 'pw'),
          throwsA(
            isA<ApiException>().having(
              (error) => error.message,
              'message',
              '邮箱或密码错误',
            ),
          ),
        );
        expect(sdk.isAuthenticated, isFalse);
      },
    );

    test('an HTTP 401 raises AuthException with the panel message', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply.raw('{"message":"请先登录"}', statusCode: 401),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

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
    });

    test('a 401 leaves the token in place', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply.raw('{"message":"请先登录"}', statusCode: 401),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter, token: 'tok');

      await expectLater(sdk.user.getInfo(), throwsA(isA<AuthException>()));

      expect(sdk.accessToken, 'tok');
      expect(sdk.isAuthenticated, isTrue);
    });

    test('a malformed body raises EnvelopeException', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <Object>[],
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await expectLater(sdk.user.getInfo(), throwsA(isA<EnvelopeException>()));
    });
  });

  group('logout', () {
    test('clears the token locally', () async {
      final adapter = MockAdapter();
      final sdk = await createAuthedTestSdk(adapter: adapter, token: 'tok');

      await sdk.logout();

      expect(sdk.accessToken, isNull);
      expect(sdk.isAuthenticated, isFalse);
      expect(adapter.requests, isEmpty);
    });
  });

  group('auth state stream', () {
    test('reports every transition once', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{'token': 'sub', 'auth_data': 'access'},
        }),
      ]);
      final sdk = await createTestSdk(adapter: adapter);
      final states = <AuthState>[];
      final subscription = sdk.authStateStream.listen(states.add);

      await sdk.login(email: 'a@b.c', password: 'pw');
      await sdk.logout();
      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();

      expect(states, <AuthState>[
        AuthState.authenticated,
        AuthState.unauthenticated,
      ]);
    });
  });
}
