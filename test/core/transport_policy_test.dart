import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

EndpointOrigin _origin(String url) => EndpointOrigin.parse(url)!;

void main() {
  group('EndpointOrigin.isSecure', () {
    test('https is secure, http is not', () {
      expect(_origin('https://panel.test').isSecure, isTrue);
      expect(_origin('http://panel.test').isSecure, isFalse);
    });
  });

  group('production policy', () {
    const policy = TransportPolicy();

    test('permits an https origin', () {
      expect(policy.permits(_origin('https://panel.test')), isTrue);
      expect(policy.permitsUri(Uri.parse('https://panel.test/x')), isTrue);
    });

    test('refuses an http origin by default', () {
      expect(policy.permits(_origin('http://panel.test')), isFalse);
      expect(policy.permitsUri(Uri.parse('http://panel.test/x')), isFalse);
    });

    test('refuses a non-http(s) scheme outright', () {
      expect(policy.permitsUri(Uri.parse('ftp://panel.test/x')), isFalse);
      expect(policy.permitsUri(Uri.parse('file:///etc/passwd')), isFalse);
    });
  });

  group('development policy', () {
    const policy = TransportPolicy.development();

    test('allows http only when explicitly opted in', () {
      expect(policy.permits(_origin('http://localhost:8080')), isTrue);
      expect(policy.permits(_origin('https://panel.test')), isTrue);
    });

    test('still refuses a non-http(s) scheme', () {
      expect(policy.permitsUri(Uri.parse('ftp://panel.test/x')), isFalse);
    });
  });

  group('redirect downgrade', () {
    test('https to http is a downgrade', () {
      expect(
        TransportPolicy.isDowngrade(
          Uri.parse('https://panel.test/a'),
          Uri.parse('http://panel.test/b'),
        ),
        isTrue,
      );
    });

    test('https to https, and http to http, are not', () {
      expect(
        TransportPolicy.isDowngrade(
          Uri.parse('https://panel.test/a'),
          Uri.parse('https://panel.test/b'),
        ),
        isFalse,
      );
      expect(
        TransportPolicy.isDowngrade(
          Uri.parse('http://panel.test/a'),
          Uri.parse('http://panel.test/b'),
        ),
        isFalse,
      );
    });
  });

  group('remote config cannot loosen the policy', () {
    test('panels.json http endpoint is rejected under production', () {
      final config = PanelsConfig.tryFromJson(<String, dynamic>{
        'cluster_id': 'c',
        'endpoints': <dynamic>[
          <String, dynamic>{'id': 'insecure', 'base_url': 'http://a.test'},
        ],
      })!;
      expect(config.endpoints, isEmpty);
      expect(config.rejected['insecure'], contains('cleartext'));
    });

    test('a transport policy field in the json is ignored', () {
      // Even if a publisher adds a field claiming http is fine, it cannot
      // change the policy, which only the host supplies.
      final config = PanelsConfig.tryFromJson(<String, dynamic>{
        'cluster_id': 'c',
        'allow_insecure_http': true,
        'transport_policy': <String, dynamic>{'allow_http': true},
        'endpoints': <dynamic>[
          <String, dynamic>{'id': 'insecure', 'base_url': 'http://a.test'},
        ],
      })!;
      expect(config.endpoints, isEmpty);
    });
  });
}
