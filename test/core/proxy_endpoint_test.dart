import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProxyEndpoint.parse', () {
    test('reads scheme, credentials and port', () {
      final endpoint = ProxyEndpoint.parse('socks5://user:pass@1.2.3.4:1080');
      expect(endpoint, isNotNull);
      expect(endpoint!.host, '1.2.3.4');
      expect(endpoint.port, 1080);
      expect(endpoint.username, 'user');
      expect(endpoint.password, 'pass');
      expect(endpoint.hasCredentials, isTrue);
    });

    test('defaults the port when it is omitted', () {
      final endpoint = ProxyEndpoint.parse('socks5://1.2.3.4');
      expect(endpoint!.port, HttpConstants.defaultProxyPort);
    });

    test('accepts a bare host:port', () {
      final endpoint = ProxyEndpoint.parse('1.2.3.4:7890');
      expect(endpoint!.host, '1.2.3.4');
      expect(endpoint.port, 7890);
      expect(endpoint.hasCredentials, isFalse);
    });

    test('falls back to the default port for an unparsable port', () {
      final endpoint = ProxyEndpoint.parse('http://host:notaport');
      expect(endpoint!.port, HttpConstants.defaultProxyPort);
    });

    test('returns null for empty or hostless input', () {
      expect(ProxyEndpoint.parse(null), isNull);
      expect(ProxyEndpoint.parse(''), isNull);
      expect(ProxyEndpoint.parse('   '), isNull);
      expect(ProxyEndpoint.parse('socks5://'), isNull);
    });

    test('keeps an @ inside the password', () {
      final endpoint = ProxyEndpoint.parse('socks5://user:p@ss@1.2.3.4:1080');
      expect(endpoint!.host, '1.2.3.4');
      expect(endpoint.username, 'user');
      expect(endpoint.password, 'p@ss');
    });

    test('keeps a colon inside the password', () {
      final endpoint = ProxyEndpoint.parse('socks5://user:p:ss@1.2.3.4:1080');
      expect(endpoint!.host, '1.2.3.4');
      expect(endpoint.username, 'user');
      expect(endpoint.password, 'p:ss');
    });

    test('never prints credentials', () {
      final endpoint = ProxyEndpoint.parse('socks5://user:pass@1.2.3.4:1080')!;
      expect(endpoint.toString(), isNot(contains('pass')));
      expect(endpoint.toString(), contains('auth'));
    });
  });
}
