import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const xboard = XboardEnvelopeParser();
  const v2board = V2boardEnvelopeParser();

  group('XboardEnvelopeParser', () {
    test('reads a success envelope', () {
      final envelope = xboard.parse(<String, dynamic>{
        'status': 'success',
        'data': <String, dynamic>{'id': 3},
        'message': '',
      });
      expect(envelope.isSuccess, isTrue);
      expect(envelope.data, <String, dynamic>{'id': 3});
    });

    test('reads a fail envelope and keeps the message', () {
      final envelope = xboard.parse(<String, dynamic>{
        'status': 'fail',
        'message': '邮箱或密码错误',
        'data': null,
      });
      expect(envelope.isSuccess, isFalse);
      expect(envelope.message, '邮箱或密码错误');
    });

    test('reads the error slot as a code', () {
      final envelope = xboard.parse(<String, dynamic>{
        'status': 'fail',
        'message': 'bad',
        'error': <Object>[500, 'bad'],
      });
      expect(envelope.errorCode, 500);
    });

    test('treats a body with data and no status as success', () {
      final envelope = xboard.parse(<String, dynamic>{
        'data': <Object>[
          <String, dynamic>{'id': 1},
        ],
        'total': 1,
      });
      expect(envelope.isSuccess, isTrue);
      expect(envelope.data, hasLength(1));
    });

    test('treats a stateless body with a message and an error as failure', () {
      final envelope = xboard.parse(<String, dynamic>{
        'data': null,
        'message': 'denied',
        'error': <Object>[403, 'denied'],
      });
      expect(envelope.isSuccess, isFalse);
      expect(envelope.message, 'denied');
    });

    test('wraps a non-map body as raw data', () {
      final envelope = xboard.parse(<Object>['a', 'b']);
      expect(envelope.isSuccess, isTrue);
      expect(envelope.data, <Object>['a', 'b']);
    });

    test('treats a null body as failure', () {
      expect(xboard.parse(null).isSuccess, isFalse);
    });

    test('extractErrorMessage prefers message and falls back to error', () {
      expect(
        xboard.extractErrorMessage(<String, dynamic>{
          'message': 'first',
          'error': <Object>[500, 'second'],
        }),
        'first',
      );
      expect(
        xboard.extractErrorMessage(<String, dynamic>{
          'error': <Object>[500, 'second'],
        }),
        'second',
      );
      expect(xboard.extractErrorMessage(null), isNull);
    });
  });

  group('V2boardEnvelopeParser', () {
    test('reads a body carrying data as success', () {
      final envelope = v2board.parse(<String, dynamic>{
        'data': <String, dynamic>{'ok': true},
      });
      expect(envelope.isSuccess, isTrue);
      expect(envelope.data, <String, dynamic>{'ok': true});
    });

    test('treats a message-only body as failure even on HTTP 200', () {
      final envelope = v2board.parse(<String, dynamic>{'message': '未登录'});
      expect(envelope.isSuccess, isFalse);
      expect(envelope.message, '未登录');
    });

    test('keeps data and message together', () {
      final envelope = v2board.parse(<String, dynamic>{
        'data': true,
        'message': 'note',
      });
      expect(envelope.isSuccess, isTrue);
      expect(envelope.message, 'note');
    });

    test('wraps a non-map body as raw data', () {
      final envelope = v2board.parse('plain text');
      expect(envelope.isSuccess, isTrue);
      expect(envelope.data, 'plain text');
    });

    test('treats a null body as failure', () {
      expect(v2board.parse(null).isSuccess, isFalse);
    });

    test('extractErrorMessage reads a plain-text body', () {
      expect(v2board.extractErrorMessage('boom'), 'boom');
      expect(
        v2board.extractErrorMessage(<String, dynamic>{'message': 'm'}),
        'm',
      );
      expect(v2board.extractErrorMessage(<String, dynamic>{}), isNull);
    });
  });
}
