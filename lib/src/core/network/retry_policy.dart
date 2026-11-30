import 'dart:async';
import 'dart:math';

import 'retry_safety.dart';

/// Bounds for one retried operation.
///
/// Every layer of the stack may retry, so the caps here exist to stop a
/// request storm: a bounded attempt count, a bounded wait per gap, and a hard
/// total budget that is checked before each new attempt.
class RetryPolicy {
  const RetryPolicy({
    this.maxAttempts = 2,
    this.initialBackoff = const Duration(milliseconds: 300),
    this.maxBackoff = const Duration(seconds: 3),
    this.totalBudget = const Duration(seconds: 20),
    this.jitter = 0.2,
  });

  /// Total tries, including the first one.
  final int maxAttempts;

  final Duration initialBackoff;
  final Duration maxBackoff;

  /// Wall-clock ceiling for the whole operation.
  final Duration totalBudget;

  /// Fraction of the backoff randomised so peers do not retry in lockstep.
  final double jitter;

  /// Runs [attempt] until it succeeds, is not retryable, or the budget runs out.
  ///
  /// The attempt counter is passed in so a caller can attach it to a log or a
  /// request header. The last error is rethrown once no more attempts remain,
  /// which keeps the original failure visible to the caller.
  Future<T> run<T>(
    Future<T> Function(int attempt) attempt, {
    required RetrySafety safety,
    required bool Function(Object error) isRetryable,
    Random? random,
  }) async {
    final started = DateTime.now();
    var next = 1;
    while (true) {
      try {
        return await attempt(next);
      } catch (error) {
        if (!safety.canRetry ||
            next >= maxAttempts ||
            !isRetryable(error) ||
            DateTime.now().difference(started) >= totalBudget) {
          rethrow;
        }
        next++;
        await Future<void>.delayed(backoffFor(next, random: random));
      }
    }
  }

  /// Delay before attempt number [attempt] (2 for the first retry).
  Duration backoffFor(int attempt, {Random? random}) {
    final exponent = attempt - 2;
    final base = initialBackoff.inMilliseconds * pow(2, exponent);
    final capped = min(base.toDouble(), maxBackoff.inMilliseconds.toDouble());
    final spread = capped * jitter;
    final source = random ?? Random();
    final extra = (source.nextDouble() * 2 - 1) * spread;
    final millis = (capped + extra).round();
    return Duration(milliseconds: millis < 0 ? 0 : millis);
  }
}
