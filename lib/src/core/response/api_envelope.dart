import '../error/flslte_exception.dart';

/// Result of parsing one API response body.
///
/// Both panels collapse into this shape, so business code never inspects the
/// raw JSON envelope again.
class ApiEnvelope<T> {
  const ApiEnvelope({
    required this.isSuccess,
    this.data,
    this.message,
    this.errorCode,
  });

  const ApiEnvelope.failure({this.message, this.errorCode})
    : isSuccess = false,
      data = null;

  final bool isSuccess;
  final T? data;
  final String? message;

  /// Business error code when the panel provided one. XBoard nests it in the
  /// `error` slot; V2Board does not expose one.
  final int? errorCode;

  ApiEnvelope<R> map<R>(R? Function(T? data) transform) => ApiEnvelope<R>(
    isSuccess: isSuccess,
    data: transform(data),
    message: message,
    errorCode: errorCode,
  );

  /// Returns the payload or throws [EnvelopeException] when missing.
  T requireData(String emptyMessage) {
    final value = data;
    if (value == null) {
      throw EnvelopeException(message ?? emptyMessage);
    }
    return value;
  }
}
