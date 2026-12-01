import '../config/constants/app_constants.dart';

/// Base type for every failure surfaced by the SDK.
///
/// Callers should catch [FlslteException] and read [message] for display.
/// [statusCode] carries the HTTP status when the failure originated from a
/// response; it is `null` for local failures.
abstract class FlslteException implements Exception {
  const FlslteException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() {
    final code = statusCode;
    if (code == null) {
      return '${AppConstants.exceptionPrefix}($runtimeType): $message';
    }
    return '${AppConstants.exceptionPrefix}($runtimeType, $code): $message';
  }
}

/// Invalid SDK configuration supplied at initialisation.
class ConfigException extends FlslteException {
  const ConfigException(super.message);
}

/// Transport failure that never reached an HTTP response.
class NetworkException extends FlslteException {
  const NetworkException(super.message);
}

/// Request exceeded the configured timeout.
class RequestTimeoutException extends FlslteException {
  const RequestTimeoutException(super.message);
}

/// Request was cancelled by the caller.
class RequestCancelledException extends FlslteException {
  const RequestCancelledException(super.message);
}

/// Server certificate did not pass platform validation.
class CertificateException extends FlslteException {
  const CertificateException(super.message);
}

/// The SDK declined to send a request because the transport policy forbids it.
///
/// Distinct from [NetworkException] on purpose: nothing left the device, so the
/// endpoint's health is unaffected and the failure must not move failover.
class TransportPolicyException extends FlslteException {
  const TransportPolicyException(super.message);
}

/// Authentication is missing, invalid or expired.
class AuthException extends FlslteException {
  const AuthException(super.message, {super.statusCode});
}

/// The server answered with a business-level failure.
class ApiException extends FlslteException {
  const ApiException(super.message, {super.statusCode});
}

/// The response body could not be decoded into the expected envelope.
class EnvelopeException extends FlslteException {
  const EnvelopeException(super.message, {super.statusCode});
}

/// The active panel does not implement the requested capability.
class UnsupportedOperationException extends FlslteException {
  const UnsupportedOperationException(super.message);
}

/// An application update could not be fetched or did not pass verification.
class UpdateException extends FlslteException {
  const UpdateException(super.message);
}
