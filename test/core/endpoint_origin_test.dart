import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EndpointOrigin.parse', () {
    test('reads scheme, host and effective port', () {
      final origin = EndpointOrigin.parse('https://panel.test');
      expect(origin, isNotNull);
      expect(origin!.scheme, 'https');
      expect(origin.host, 'panel.test');
      expect(origin.port, 443);
    });

    test('rejects a non-http scheme and a host-less url', () {
      expect(EndpointOrigin.parse('ftp://panel.test'), isNull);
      expect(EndpointOrigin.parse('https://'), isNull);
      expect(EndpointOrigin.parse('panel.test'), isNull);
    });

    test('trims surrounding whitespace', () {
      expect(
        EndpointOrigin.parse('  https://panel.test/  ')?.host,
        'panel.test',
      );
    });
  });

  group('EndpointOrigin.matches', () {
    final origin = EndpointOrigin.parse('https://panel.test')!;

    test('matches the exact origin', () {
      expect(
        origin.matches(Uri.parse('https://panel.test/api/v1/user/info')),
        isTrue,
      );
    });

    test('rejects a look-alike domain that shares the prefix', () {
      // The old startsWith(origin) check accepted this and leaked the token.
      expect(
        origin.matches(
          Uri.parse('https://panel.test.evil.com/api/v1/user/info'),
        ),
        isFalse,
      );
      expect(
        origin.matches(Uri.parse('https://panel.test-marketing.com/x')),
        isFalse,
      );
    });

    test('rejects a different port', () {
      expect(
        origin.matches(Uri.parse('https://panel.test:8443/api/v1/user/info')),
        isFalse,
      );
    });

    test('rejects a different scheme', () {
      expect(
        origin.matches(Uri.parse('http://panel.test/api/v1/user/info')),
        isFalse,
      );
    });

    test(
      'treats host case and an explicit default port as the same origin',
      () {
        expect(origin.matches(Uri.parse('https://PANEL.TEST/x')), isTrue);
        expect(origin.matches(Uri.parse('https://panel.test:443/x')), isTrue);
      },
    );

    test('compares endpoints with the same triple as equal', () {
      final a = EndpointOrigin.parse('https://PANEL.TEST:443')!;
      expect(a, origin);
      expect(a.hashCode, origin.hashCode);
    });
  });
}
