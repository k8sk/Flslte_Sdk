import 'dart:math';

import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

class _Flaky {
  _Flaky(this.failures);
  final int failures;
  int calls = 0;

  Future<String> call(int attempt) async {
    calls++;
    if (calls <= failures) {
      throw const NetworkException('reset');
    }
    return 'ok';
  }
}

void main() {
  const policy = RetryPolicy(
    maxAttempts: 3,
    initialBackoff: Duration(milliseconds: 1),
    maxBackoff: Duration(milliseconds: 4),
    jitter: 0,
  );

  bool alwaysRetryable(Object _) => true;

  group('attempt budget', () {
    test('retries a safe request up to maxAttempts', () async {
      final flaky = _Flaky(2);
      final result = await policy.run(
        flaky.call,
        safety: RetrySafety.safe,
        isRetryable: alwaysRetryable,
      );
      expect(result, 'ok');
      expect(flaky.calls, 3);
    });

    test('gives up after maxAttempts and rethrows the last error', () async {
      final flaky = _Flaky(5);
      await expectLater(
        policy.run(
          flaky.call,
          safety: RetrySafety.safe,
          isRetryable: alwaysRetryable,
        ),
        throwsA(isA<NetworkException>()),
      );
      expect(flaky.calls, 3);
    });

    test('never retries a non-retryable request', () async {
      final flaky = _Flaky(5);
      await expectLater(
        policy.run(
          flaky.call,
          safety: RetrySafety.never,
          isRetryable: alwaysRetryable,
        ),
        throwsA(isA<NetworkException>()),
      );
      expect(flaky.calls, 1, reason: 'a never-safe request must be sent once');
    });

    test('does not retry an error the predicate rejects', () async {
      final flaky = _Flaky(5);
      await expectLater(
        policy.run(
          flaky.call,
          safety: RetrySafety.safe,
          isRetryable: (_) => false,
        ),
        throwsA(isA<NetworkException>()),
      );
      expect(flaky.calls, 1);
    });
  });

  group('budget exhaustion', () {
    test('stops once the total budget is spent', () async {
      const tight = RetryPolicy(
        maxAttempts: 100,
        initialBackoff: Duration(milliseconds: 30),
        maxBackoff: Duration(milliseconds: 30),
        totalBudget: Duration(milliseconds: 20),
        jitter: 0,
      );
      final flaky = _Flaky(1000);
      await expectLater(
        tight.run(
          flaky.call,
          safety: RetrySafety.safe,
          isRetryable: alwaysRetryable,
        ),
        throwsA(isA<NetworkException>()),
      );
      expect(flaky.calls, lessThan(5));
    });
  });

  group('backoff', () {
    test('grows exponentially and is capped', () {
      final random = Random(1);
      final first = policy.backoffFor(2, random: random);
      final second = policy.backoffFor(3, random: random);
      final far = policy.backoffFor(12, random: random);
      expect(first, const Duration(milliseconds: 1));
      expect(second, const Duration(milliseconds: 2));
      expect(far, lessThanOrEqualTo(const Duration(milliseconds: 4)));
    });

    test('jitter keeps the delay within ±fraction of the base', () {
      const jittered = RetryPolicy(
        initialBackoff: Duration(milliseconds: 1000),
        maxBackoff: Duration(seconds: 10),
        jitter: 0.2,
      );
      for (var i = 0; i < 50; i++) {
        final delay = jittered.backoffFor(2, random: Random(i)).inMilliseconds;
        expect(delay, inInclusiveRange(800, 1200));
      }
    });
  });
}
