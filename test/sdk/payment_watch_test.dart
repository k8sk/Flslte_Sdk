import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mock_adapter.dart';
import '../support/sdk_harness.dart';

void main() {
  group('watchPaymentStatus', () {
    test('stops on the first settled status', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 3}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final results = await sdk.order
          .watchPaymentStatus('T', interval: const Duration(milliseconds: 1))
          .toList();

      expect(results, hasLength(1));
      expect(results.single.isSettled, isTrue);
      expect(results.single.isPaid, isTrue);
      expect(adapter.requests.single.path, '/api/v1/user/order/check');
    });

    test('polls until the order settles', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 0}),
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 0}),
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 3}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final results = await sdk.order
          .watchPaymentStatus('T', interval: const Duration(milliseconds: 1))
          .toList();

      expect(results.map((result) => result.orderStatus), <int>[0, 0, 3]);
      expect(adapter.requests, hasLength(3));
    });

    test('stops after maxAttempts without an error', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 0}),
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 0}),
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 0}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final results = await sdk.order
          .watchPaymentStatus(
            'T',
            interval: const Duration(milliseconds: 1),
            maxAttempts: 2,
          )
          .toList();

      expect(results, hasLength(2));
      expect(adapter.requests, hasLength(2));
      expect(adapter.pendingReplyCount, 1, reason: 'the third poll never ran');
    });

    test('a cancelled token ends the watch before the next poll', () async {
      final adapter = MockAdapter();
      final sdk = await createAuthedTestSdk(adapter: adapter);
      final cancelToken = CancelToken()..cancel();

      final results = await sdk.order
          .watchPaymentStatus(
            'T',
            interval: const Duration(milliseconds: 1),
            cancelToken: cancelToken,
          )
          .toList();

      expect(results, isEmpty);
      expect(adapter.requests, isEmpty);
    });

    test('cancelling the subscription stops the polling', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 0}),
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 0}),
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 0}),
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 0}),
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 0}),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      final firstEvent = Completer<PaymentStatusResult>();
      late final StreamSubscription<PaymentStatusResult> subscription;
      subscription = sdk.order
          .watchPaymentStatus('T', interval: const Duration(milliseconds: 1))
          .listen(firstEvent.complete);
      await firstEvent.future;

      final requestsAtCancel = adapter.requests.length;
      // Completes only once the generator has stopped at its next yield, so
      // no further poll can start afterwards.
      await subscription.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(adapter.requests.length, requestsAtCancel);
    });

    test('a failing check ends the stream with the error', () async {
      final adapter = MockAdapter(<MockReply>[
        MockReply.json(<String, dynamic>{'status': 'success', 'data': 0}),
        const MockReply.raw('{"message":"boom"}', statusCode: 500),
      ]);
      final sdk = await createAuthedTestSdk(adapter: adapter);

      await expectLater(
        sdk.order
            .watchPaymentStatus('T', interval: const Duration(milliseconds: 1))
            .toList(),
        throwsA(isA<ApiException>()),
      );
      expect(adapter.requests, hasLength(2));
    });

    test('works for both panels', () async {
      for (final panel in <String>['xboard', 'v2board']) {
        final envelope = panel == 'xboard'
            ? <String, dynamic>{'status': 'success', 'data': 4}
            : <String, dynamic>{'data': 4};
        final adapter = MockAdapter(<MockReply>[MockReply.json(envelope)]);
        final sdk = await createAuthedTestSdk(
          adapter: adapter,
          panelType: panel,
        );

        final results = await sdk.order
            .watchPaymentStatus('T', interval: const Duration(milliseconds: 1))
            .toList();

        expect(results.single.status, PaymentStatus.superseded);
        await sdk.dispose();
      }
    });
  });
}
