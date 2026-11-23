import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flslte_sdk/src/core/error/exception_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthHeaderStyle', () {
    test('bearer prefixes the token', () {
      expect(AuthHeaderStyle.bearer.format('abc'), 'Bearer abc');
    });

    test('raw leaves the token untouched', () {
      expect(AuthHeaderStyle.raw.format('abc'), 'abc');
    });

    test('xboard and v2board declare the expected styles', () {
      expect(XboardProfile.headerStyle, AuthHeaderStyle.bearer);
      expect(V2boardProfile.headerStyle, AuthHeaderStyle.raw);
    });
  });

  group('PanelType', () {
    test('parses both panel names case insensitively', () {
      expect(PanelType.parse('xboard').value, 'xboard');
      expect(PanelType.parse('XBoard').value, 'xboard');
      expect(PanelType.parse(' v2board ').value, 'v2board');
    });

    test('rejects any other value with a ConfigException', () {
      expect(() => PanelType.parse('clash'), throwsA(isA<ConfigException>()));
    });
  });

  group('ExceptionMapper', () {
    const messages = SdkErrorMessages();
    const mapper = ExceptionMapper(messages);

    test('maps a 401 to AuthException', () {
      final mapped = mapper.map(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          response: Response<Object?>(
            requestOptions: RequestOptions(path: '/x'),
            statusCode: 401,
          ),
          type: DioExceptionType.badResponse,
        ),
      );
      expect(mapped, isA<AuthException>());
      expect(mapped.statusCode, 401);
    });

    test('maps a 403 to AuthException', () {
      final mapped = mapper.map(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          response: Response<Object?>(
            requestOptions: RequestOptions(path: '/x'),
            statusCode: 403,
          ),
          type: DioExceptionType.badResponse,
        ),
      );
      expect(mapped, isA<AuthException>());
    });

    test('maps a 500 business failure to ApiException', () {
      final mapped = mapper.map(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          response: Response<Object?>(
            requestOptions: RequestOptions(path: '/x'),
            statusCode: 500,
          ),
          type: DioExceptionType.badResponse,
        ),
        serverMessage: '套餐已售罄',
      );
      expect(mapped, isA<ApiException>());
      expect(mapped.message, '套餐已售罄');
    });

    test('prefers the server message over the localised fallback', () {
      final mapped = mapper.map(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          response: Response<Object?>(
            requestOptions: RequestOptions(path: '/x'),
            statusCode: 422,
          ),
          type: DioExceptionType.badResponse,
        ),
        serverMessage: '邮箱已被注册',
      );
      expect(mapped.message, '邮箱已被注册');
    });

    test('ignores a blank server message', () {
      final mapped = mapper.map(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          response: Response<Object?>(
            requestOptions: RequestOptions(path: '/x'),
            statusCode: 422,
          ),
          type: DioExceptionType.badResponse,
        ),
        serverMessage: '   ',
      );
      expect(mapped.message, messages.validationFailed);
    });

    test('maps a connection timeout to RequestTimeoutException', () {
      final mapped = mapper.map(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.connectionTimeout,
        ),
      );
      expect(mapped, isA<RequestTimeoutException>());
    });

    test('maps a cancel to RequestCancelledException', () {
      final mapped = mapper.map(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.cancel,
        ),
      );
      expect(mapped, isA<RequestCancelledException>());
    });

    test('maps a bad certificate to CertificateException', () {
      final mapped = mapper.map(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.badCertificate,
        ),
      );
      expect(mapped, isA<CertificateException>());
    });

    test('maps a connection error to NetworkException', () {
      final mapped = mapper.map(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.connectionError,
        ),
      );
      expect(mapped, isA<NetworkException>());
    });

    test('maps an unknown transport failure to NetworkException', () {
      final mapped = mapper.map(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.unknown,
        ),
      );
      expect(mapped, isA<NetworkException>());
    });
  });

  group('FlslteException', () {
    test('reports its type and message', () {
      const error = ApiException('bad request', statusCode: 400);
      expect(error.toString(), contains('ApiException'));
      expect(error.toString(), contains('400'));
      expect(error.toString(), contains('bad request'));
    });

    test('omits the status when there is none', () {
      const error = NetworkException('offline');
      expect(error.statusCode, isNull);
      expect(error.toString(), contains('offline'));
    });
  });
}
