import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mock_adapter.dart';
import '../support/sdk_harness.dart';

void main() {
  group('coupons', () {
    test('check posts the code, plan and period', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{'code': 'SAVE', 'discount': 200, 'type': 1},
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final coupon = await sdk.coupon.check(
        code: 'SAVE',
        planId: 2,
        period: OrderPeriod.monthly,
      );

      final request = adapter.requests.single;
      expect(request.path, '/api/v1/user/coupon/check');
      expect(request.jsonBody, <String, dynamic>{
        'code': 'SAVE',
        'plan_id': 2,
        'period': 'month_price',
      });
      expect(coupon.code, 'SAVE');
    });

    test('an invalid coupon surfaces the panel message', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'fail', 'message': '优惠券无效'}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await expectLater(
        sdk.coupon.check(code: 'BAD'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            '优惠券无效',
          ),
        ),
      );
    });
  });

  group('knowledge base', () {
    test('groups articles by category', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{
            'Getting started': <Object>[
              <String, dynamic>{'id': 1, 'title': 'Install', 'body': 'Body'},
            ],
          },
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final grouped = await sdk.knowledge.getArticles(language: 'zh-CN');

      expect(adapter.requests.single.path, '/api/v1/user/knowledge/fetch');
      expect(grouped.keys, contains('Getting started'));
      expect(grouped['Getting started']!.single.title, 'Install');
    });

    test('the language query is sent', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{},
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await sdk.knowledge.getArticles(language: 'en-US', keyword: 'vpn');

      expect(adapter.requests.single.query, <String, String>{
        'language': 'en-US',
        'keyword': 'vpn',
      });
    });
  });

  group('site config', () {
    test('public config decodes without a token', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{
            'is_email_verify': 1,
            'tos_url': 'https://panel.test/tos',
            'plan_change_enable': 1,
          },
        }),
      ]);
      final sdk = await createTestSdk(adapter: adapter);

      final config = await sdk.appConfig.getPublicConfig();

      expect(config.requiresEmailCode, isTrue);
      expect(config.tosUrl, 'https://panel.test/tos');
      expect(
        adapter.requests.single.headers.containsKey(
          HttpConstants.headerAuthorization,
        ),
        isFalse,
      );
    });
  });
}
