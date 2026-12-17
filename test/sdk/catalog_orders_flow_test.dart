import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mock_adapter.dart';
import '../support/sdk_harness.dart';

void main() {
  group('orders', () {
    test('createOrder posts plan, period and coupon', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': 'TRADE-1',
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final tradeNo = await sdk.order.createOrder(
        planId: 2,
        period: OrderPeriod.monthly,
        couponCode: 'SAVE',
      );

      final request = adapter.requests.single;
      expect(request.path, '/api/v1/user/order/save');
      expect(request.jsonBody, <String, dynamic>{
        'plan_id': 2,
        'period': 'month_price',
        'coupon_code': 'SAVE',
      });
      expect(tradeNo, 'TRADE-1');
    });

    test('createOrder refuses a period the panel cannot sell', () async {
      final adapter = MockAdapter();
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await expectLater(
        sdk.order.createOrder(planId: 1, period: 'not_a_period'),
        throwsA(isA<ApiException>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('deposit is v2board only and sends cents', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'data': 'DEPOSIT-1'}),
      ]);
      final sdk = await createAuthedTestSdk(
        adapter: adapter,
        panelType: 'v2board',
      );

      final tradeNo = await sdk.order.createDepositOrder(amountCents: 1000);

      final request = adapter.requests.single;
      expect(request.path, '/api/v1/user/order/save');
      expect(request.jsonBody, containsPair('deposit_amount', 1000));
      expect(request.jsonBody, containsPair('period', 'deposit'));
      expect(tradeNo, 'DEPOSIT-1');
    });

    test('deposit refuses a non-positive amount without a request', () async {
      final adapter = MockAdapter();
      final sdk = await createAuthedTestSdk(
        adapter: adapter,
        panelType: 'v2board',
      );

      await expectLater(
        sdk.order.createDepositOrder(amountCents: 0),
        throwsA(isA<ApiException>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('checkout maps the instruction types', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'type': 0, 'data': 'qr-payload'}),
        MockReply.json(<String, dynamic>{'type': 1, 'data': 'https://pay'}),
        MockReply.json(<String, dynamic>{'type': -1, 'data': null}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final qr = await sdk.order.checkout(tradeNo: 'T');
      expect(qr.isQrCode, isTrue);
      expect(qr.target, 'qr-payload');

      final redirect = await sdk.order.checkout(tradeNo: 'T');
      expect(redirect.isRedirect, isTrue);
      expect(redirect.target, 'https://pay');

      final free = await sdk.order.checkout(tradeNo: 'T');
      expect(free.isFree, isTrue);
      expect(free.isSettled, isTrue);
    });

    test('checkout sends the wire fields both panels expect', () async {
      // XBoard reads `$request->input('method')` and `$request->input('token')`
      // in its checkout controller; the V2Board branch is pinned by this mock
      // contract so a constant rename cannot silently change the body.
      for (final panel in <String>['xboard', 'v2board']) {
        final adapter = MockAdapter(<MockReply>[
          MockReply.json(<String, dynamic>{'type': 0, 'data': 'qr'}),
        ]);
        final sdk = await createAuthedTestSdk(
          adapter: adapter,
          panelType: panel,
        );

        await sdk.order.checkout(
          tradeNo: 'T-1',
          paymentMethodId: 7,
          stripeToken: 'stripe-tok',
        );

        expect(adapter.requests.single.jsonBody, <String, dynamic>{
          'trade_no': 'T-1',
          'method': 7,
          'token': 'stripe-tok',
        }, reason: '$panel checkout body drifted from the wire contract');
        await sdk.dispose();
      }
    });

    test('coupon check posts code, plan and period on both panels', () async {
      final payload = <String, dynamic>{
        'id': 1,
        'code': 'SAVE',
        'name': 'Save',
        'type': 2,
        'value': 20,
      };
      for (final panel in <String>['xboard', 'v2board']) {
        final envelope = panel == 'xboard'
            ? <String, dynamic>{'status': 'success', 'data': payload}
            : <String, dynamic>{'data': payload};
        final adapter = MockAdapter(<MockReply>[MockReply.json(envelope)]);
        final sdk = await createAuthedTestSdk(
          adapter: adapter,
          panelType: panel,
        );

        final coupon = await sdk.coupon.check(
          code: 'SAVE',
          planId: 2,
          period: OrderPeriod.monthly,
        );

        expect(adapter.requests.single.jsonBody, <String, dynamic>{
          'code': 'SAVE',
          'plan_id': 2,
          'period': 'month_price',
        }, reason: '$panel coupon body drifted from the wire contract');
        expect(coupon.isPercentage, isTrue);
        await sdk.dispose();
      }
    });

    test('payment status maps to a terminal verdict', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 3}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final result = await sdk.order.checkPaymentStatus('T');

      expect(adapter.requests.single.path, '/api/v1/user/order/check');
      expect(result.isSettled, isTrue);
    });
  });

  group('invite and notice', () {
    test('invite link is built from the panel template', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{
            'codes': <Object>[
              <String, dynamic>{'code': 'ABC123'},
            ],
          },
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final link = await sdk.invite.buildInviteLink();

      expect(link, contains('ABC123'));
    });

    test('notices decode from the stateless list shape', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'data': <Object>[
            <String, dynamic>{'id': 1, 'title': 'Hello', 'content': 'Body'},
          ],
          'total': 1,
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final notices = await sdk.notice.getNotices();

      expect(notices, hasLength(1));
      expect(notices.single.title, 'Hello');
    });
  });
}
