import 'package:dio/dio.dart';

import '../contracts/order_api.dart';
import '../models/payment_status.dart';

/// Polling helper over `OrderApi.checkPaymentStatus`.
extension OrderPaymentWatcher on OrderApi {
  /// Polls the status of [tradeNo] until it settles.
  ///
  /// Emits one `PaymentStatusResult` per completed check and closes the stream
  /// as soon as `result.isSettled` is true. The stream ends after
  /// [maxAttempts] checks when provided, when [cancelToken] is cancelled
  /// (checked before each new poll; an in-flight request is not aborted), or
  /// when the listener cancels its subscription.
  ///
  /// A failing check — network loss, a disposed SDK — puts the error on the
  /// stream and closes it; a transport failure after `dispose` therefore ends
  /// the watch instead of hanging.
  ///
  /// [interval] spaces the polls out; the last emission is never followed by
  /// another delay.
  Stream<PaymentStatusResult> watchPaymentStatus(
    String tradeNo, {
    Duration interval = const Duration(seconds: 3),
    int? maxAttempts,
    CancelToken? cancelToken,
  }) async* {
    for (
      var attempt = 0;
      maxAttempts == null || attempt < maxAttempts;
      attempt++
    ) {
      if (cancelToken?.isCancelled ?? false) {
        return;
      }
      final status = await checkPaymentStatus(tradeNo);
      yield status;
      if (status.isSettled) {
        return;
      }
      await Future<void>.delayed(interval);
    }
  }
}
