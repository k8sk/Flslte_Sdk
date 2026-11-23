import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mock_adapter.dart';
import '../support/sdk_harness.dart';

void main() {
  group('user profile', () {
    test('decodes the info payload', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{
            'email': 'a@b.c',
            'balance': 2500,
            'commission_balance': 100,
            'is_admin': 0,
            'plan_id': 3,
          },
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final info = await sdk.user.getInfo();

      expect(adapter.requests.single.path, '/api/v1/user/info');
      expect(info.email, 'a@b.c');
      expect(info.balanceCents, 2500);
    });

    test('validateToken reports false instead of throwing on 401', () async {
      final adapter = MockAdapter(<MockReply>[
        const MockReply.raw('{"message":"unauthorized"}', statusCode: 401),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      expect(await sdk.user.validateToken(), isFalse);
    });

    test('validateToken reports true for a live token', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{'email': 'a@b.c'},
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      expect(await sdk.user.validateToken(), isTrue);
    });

    test('updatePreferences sends only the shaped fields', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': true}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await sdk.user.updatePreferences(
        const UserPreferences(remindExpire: true, remindTraffic: false),
      );

      expect(adapter.requests.single.path, '/api/v1/user/update');
      expect(adapter.requests.single.jsonBody, <String, dynamic>{
        'remind_expire': 1,
        'remind_traffic': 0,
      });
    });

    test('changePassword posts both passwords', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': true}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await sdk.user.changePassword(oldPassword: 'old', newPassword: 'new');

      expect(adapter.requests.single.path, '/api/v1/user/changePassword');
      expect(adapter.requests.single.jsonBody, <String, dynamic>{
        'old_password': 'old',
        'new_password': 'new',
      });
    });

    test('resetSubscriptionToken returns the new url', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': 'https://panel.test/s/new',
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final url = await sdk.user.resetSubscriptionToken();

      expect(adapter.requests.single.path, '/api/v1/user/resetSecurity');
      expect(url, 'https://panel.test/s/new');
    });

    test('sessions decode from the panel map shape', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <Object>[
            <String, dynamic>{
              'id': 'session-1',
              'ip': '1.2.3.4',
              'last_used_at': 1700000000,
            },
          ],
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final sessions = await sdk.user.getSessions();

      expect(sessions, hasLength(1));
      expect(sessions.single.id, 'session-1');
    });

    test('removeSession posts the identifier', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': true}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await sdk.user.removeSession('session-1');

      expect(adapter.requests.single.path, '/api/v1/user/removeActiveSession');
      expect(
        adapter.requests.single.jsonBody,
        containsPair('session_id', 'session-1'),
      );
    });

    test('transferCommissionToBalance posts the amount', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': true}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await sdk.user.transferCommissionToBalance(amountCents: 500);

      expect(adapter.requests.single.path, '/api/v1/user/transfer');
      expect(
        adapter.requests.single.jsonBody,
        containsPair('transfer_amount', 500),
      );
    });

    test('xboard refuses telegram unbind without a request', () async {
      final adapter = MockAdapter();
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await expectLater(
        sdk.user.unbindTelegram(),
        throwsA(isA<UnsupportedOperationException>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('v2board unbinds telegram through its own endpoint', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'data': true}),
      ]);
      final sdk = await createAuthedTestSdk(
        adapter: adapter,
        panelType: 'v2board',
      );

      await sdk.user.unbindTelegram();

      expect(adapter.requests.single.path, '/api/v1/user/unbindTelegram');
    });
  });

  group('tickets', () {
    test('ticket list decodes', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <Object>[
            <String, dynamic>{
              'id': 1,
              'subject': 'Help',
              'level': 1,
              'status': 0,
              'created_at': 1700000000,
              'updated_at': 1700000001,
            },
          ],
        }),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final tickets = await sdk.ticket.getTickets();

      expect(tickets, hasLength(1));
      expect(tickets.single.subject, 'Help');
    });

    test('createTicket posts subject, message and level', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': true}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await sdk.ticket.createTicket(subject: 'S', message: 'M', level: 1);

      final request = adapter.requests.single;
      expect(request.path, '/api/v1/user/ticket/save');
      expect(request.jsonBody, <String, dynamic>{
        'subject': 'S',
        'message': 'M',
        'level': 1,
      });
    });

    test('replyTicket posts the message', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': true}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await sdk.ticket.replyTicket(id: 7, message: 'hi');

      expect(adapter.requests.single.path, '/api/v1/user/ticket/reply');
      expect(adapter.requests.single.jsonBody, containsPair('id', 7));
    });

    test('closeTicket posts the identifier', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': true}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await sdk.ticket.closeTicket(7);

      expect(adapter.requests.single.path, '/api/v1/user/ticket/close');
    });

    test('requestWithdrawal posts method and account', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': true}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await sdk.ticket.requestWithdrawal(method: 'alipay', account: 'a@b.c');

      expect(adapter.requests.single.path, '/api/v1/user/ticket/withdraw');
      expect(adapter.requests.single.jsonBody, <String, dynamic>{
        'withdraw_method': 'alipay',
        'withdraw_account': 'a@b.c',
      });
    });
  });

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
