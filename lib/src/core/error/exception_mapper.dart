import 'package:dio/dio.dart';

import '../config/constants/http_constants.dart';
import '../config/error_messages.dart';
import 'flslte_exception.dart';

/// Converts a [DioException] into the SDK exception hierarchy.
///
/// The mapper only classifies; message extraction is delegated to the caller
/// so that a panel-specific body shape can be supplied.
class ExceptionMapper {
  const ExceptionMapper(this.messages);

  final SdkErrorMessages messages;

  FlslteException map(DioException error, {String? serverMessage}) {
    final statusCode = error.response?.statusCode;
    if (statusCode == null) {
      return _mapTransport(error, serverMessage);
    }
    return _mapStatus(statusCode, serverMessage);
  }

  FlslteException _mapTransport(DioException error, String? serverMessage) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return RequestTimeoutException(messages.requestTimeout);
      case DioExceptionType.cancel:
        return RequestCancelledException(messages.requestCancelled);
      case DioExceptionType.badCertificate:
        return CertificateException(messages.certificateRejected);
      case DioExceptionType.connectionError:
        return NetworkException(messages.networkUnreachable);
      case DioExceptionType.badResponse:
      case DioExceptionType.unknown:
      case DioExceptionType.transformTimeout:
        return NetworkException(
          _preferred(serverMessage, messages.networkUnreachable),
        );
    }
  }

  FlslteException _mapStatus(int statusCode, String? serverMessage) {
    if (statusCode == HttpConstants.statusUnauthorized) {
      return AuthException(
        _preferred(serverMessage, messages.unauthorized),
        statusCode: statusCode,
      );
    }
    if (statusCode == HttpConstants.statusForbidden) {
      return AuthException(
        _preferred(serverMessage, messages.forbidden),
        statusCode: statusCode,
      );
    }
    return ApiException(
      _preferred(serverMessage, _defaultForStatus(statusCode)),
      statusCode: statusCode,
    );
  }

  String _defaultForStatus(int statusCode) {
    switch (statusCode) {
      case HttpConstants.statusBadRequest:
        return messages.requestFailed;
      case HttpConstants.statusNotFound:
        return messages.notFound;
      case HttpConstants.statusValidationFailed:
        return messages.validationFailed;
      case HttpConstants.statusTooManyRequests:
        return messages.tooManyRequests;
      default:
        return statusCode >= HttpConstants.statusServerError
            ? messages.serverError
            : messages.requestFailed;
    }
  }

  String _preferred(String? serverMessage, String fallback) {
    final text = serverMessage?.trim();
    return text == null || text.isEmpty ? fallback : text;
  }
}
