import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mock_adapter.dart';
import '../support/sdk_harness.dart';

void main() {
  group('xboard gift card', () {
    test('redeems through the gift-card endpoint', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': true}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await sdk.user.redeemGiftCard(code: '  GIFT-1  ');

      expect(adapter.requests.single.path, '/api/v1/user/gift-card/redeem');
      expect(adapter.requests.single.jsonBody, <String, dynamic>{
        'code': 'GIFT-1',
      });
    });

    test('a reward object is a successful redemption', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'message': '兑换成功！',
          'data': <String, dynamic>{
            'message': '兑换成功！',
            'rewards': <String, dynamic>{'balance': 100},
            'invite_rewards': null,
            'template_name': '新年礼包',
          },
          'error': null,
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await sdk.user.redeemGiftCard(code: 'GIFT-3');

      expect(adapter.requests.single.path, '/api/v1/user/gift-card/redeem');
    });

    test('a data: false reply is a rejection, not a success', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': false,
          'message': 'invalid code',
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await expectLater(
        sdk.user.redeemGiftCard(code: 'GIFT-1'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            'invalid code',
          ),
        ),
      );
    });
  });

  group('v2board gift card', () {
    test('uses the older endpoint and giftcard field', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'data': true}),
      ]);
      final sdk = await createAuthedTestSdk(
        adapter: adapter,
        panelType: 'v2board',
      );

      await sdk.user.redeemGiftCard(code: 'GIFT-2');

      expect(adapter.requests.single.path, '/api/v1/user/redeemgiftcard');
      expect(adapter.requests.single.jsonBody, <String, dynamic>{
        'giftcard': 'GIFT-2',
      });
    });

    test('a failed v2board envelope throws its message', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'data': null,
          'message': 'the gift card has expired',
        }),
      ]);
      final sdk = await createAuthedTestSdk(
        adapter: adapter,
        panelType: 'v2board',
      );

      await expectLater(
        sdk.user.redeemGiftCard(code: 'GIFT-2'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            'the gift card has expired',
          ),
        ),
      );
    });
  });

  test('both panels advertise gift-card redemption', () {
    expect(XboardProfile.capabilities.supportsGiftCard, isTrue);
    expect(V2boardProfile.capabilities.supportsGiftCard, isTrue);
  });
}
