import 'dart:convert';

import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/config_fixture.dart';

void main() {
  group('RFC 8785 canonical form', () {
    test('sorts object keys by UTF-16 code unit', () {
      final value = jsonDecode('{"b":2,"a":1,"\\u00e9":3,"A":4}');
      expect(Jcs.canonicalString(value), '{"A":4,"a":1,"b":2,"é":3}');
    });

    test('emits no insignificant whitespace', () {
      final value = jsonDecode('{"a": [1, 2, {"b": null}], "c": true}');
      expect(Jcs.canonicalString(value), '{"a":[1,2,{"b":null}],"c":true}');
    });

    test('renders numbers as ES6 requires', () {
      expect(Jcs.canonicalString(1000), '1000');
      expect(Jcs.canonicalString(100.0), '100');
      expect(Jcs.canonicalString(-0.0), '0');
      expect(Jcs.canonicalString(0.0), '0');
      expect(Jcs.canonicalString(3.14), '3.14');
      expect(Jcs.canonicalString(1234567890123), '1234567890123');
    });

    test('uses ECMAScript exponent rules, not blanket expansion', () {
      // RFC 8785 defers to ES6 Number::toString. Plain decimal is used only
      // while 1e-7 < |x| < 1e21; outside that range an explicit exponent is
      // mandatory, so these must NOT be expanded.
      expect(Jcs.canonicalString(1.5e-7), '1.5e-7');
      expect(Jcs.canonicalString(1e-7), '1e-7');
      expect(Jcs.canonicalString(1e21), '1e+21');
      expect(Jcs.canonicalString(1e30), '1e+30');
      expect(Jcs.canonicalString(1e-27), '1e-27');
      // Inside the range, plain decimal.
      expect(Jcs.canonicalString(1e-6), '0.000001');
      expect(Jcs.canonicalString(1e20), '100000000000000000000');
    });

    test('matches the RFC 8785 Appendix B vectors', () {
      final vectors = <double, String>{
        0: '0',
        -0.0: '0',
        1: '1',
        -1: '-1',
        1.5: '1.5',
        333333333.33333329: '333333333.3333333',
        4.50: '4.5',
        2e-3: '0.002',
        0.1: '0.1',
        100: '100',
        9007199254740992.0: '9007199254740992',
        9007199254740994.0: '9007199254740994',
        5e-324: '5e-324',
        1.7976931348623157e308: '1.7976931348623157e+308',
      };
      vectors.forEach((value, expected) {
        expect(
          Jcs.canonicalString(value),
          expected,
          reason: 'canonical form of $value',
        );
      });
    });

    test('rejects non-finite numbers', () {
      expect(() => Jcs.canonicalString(double.nan), throwsArgumentError);
      expect(() => Jcs.canonicalString(double.infinity), throwsArgumentError);
      expect(
        () => Jcs.canonicalString(double.negativeInfinity),
        throwsArgumentError,
      );
    });

    test('escapes strings so they round-trip', () {
      const text = 'quote " backslash \\ newline \n';
      expect(jsonDecode(Jcs.canonicalString(text)), text);
    });
  });

  group('Ed25519 manifest signature', () {
    test('a genuine signature verifies over the canonical body', () async {
      final fixture = await SigningFixture.create();
      final files = <String, List<int>>{'panels.json': utf8Bytes('{"a":1}')};
      final body = manifestBody(generation: 1, files: files);
      final manifest = ConfigManifest.tryParse(
        utf8Bytes(await fixture.signManifest(body)),
      )!;

      final verifier = ConfigSignatureVerifier(fixture.trustStore);
      expect(await verifier.verify(manifest), isTrue);
    });

    test('rejects a body altered after signing', () async {
      final fixture = await SigningFixture.create();
      final files = <String, List<int>>{'panels.json': utf8Bytes('{"a":1}')};
      final signed = await fixture.signManifest(
        manifestBody(generation: 1, files: files),
      );
      final tampered = signed.replaceFirst('"generation":1', '"generation":2');
      final manifest = ConfigManifest.tryParse(utf8Bytes(tampered))!;

      final verifier = ConfigSignatureVerifier(fixture.trustStore);
      expect(await verifier.verify(manifest), isFalse);
    });

    test('rejects a signature from an untrusted key', () async {
      final signer = await SigningFixture.create();
      final stranger = await SigningFixture.create();
      final files = <String, List<int>>{'a.json': utf8Bytes('{}')};
      final manifest = ConfigManifest.tryParse(
        utf8Bytes(
          await signer.signManifest(manifestBody(generation: 1, files: files)),
        ),
      )!;

      final verifier = ConfigSignatureVerifier(stranger.trustStore);
      expect(await verifier.verify(manifest), isFalse);
    });

    test('rejects an unknown key id even with a valid key present', () async {
      final fixture = await SigningFixture.create();
      final files = <String, List<int>>{'a.json': utf8Bytes('{}')};
      final manifest = ConfigManifest.tryParse(
        utf8Bytes(
          await fixture.signManifest(
            manifestBody(generation: 1, files: files),
            signKeyId: 'retired-key',
          ),
        ),
      )!;

      final verifier = ConfigSignatureVerifier(fixture.trustStore);
      expect(await verifier.verify(manifest), isFalse);
    });

    test('rejects a manifest that carries no signature at all', () async {
      final fixture = await SigningFixture.create();
      final files = <String, List<int>>{'a.json': utf8Bytes('{}')};
      final manifest = ConfigManifest.tryParse(
        utf8Bytes(jsonEncode(manifestBody(generation: 1, files: files))),
      )!;

      final verifier = ConfigSignatureVerifier(fixture.trustStore);
      expect(await verifier.verify(manifest), isFalse);
    });

    test('rejects a non-Ed25519 algorithm', () async {
      final fixture = await SigningFixture.create();
      final files = <String, List<int>>{'a.json': utf8Bytes('{}')};
      final manifest = ConfigManifest.tryParse(
        utf8Bytes(
          await fixture.signManifest(
            manifestBody(generation: 1, files: files),
            algorithm: 'RSA-SHA256',
          ),
        ),
      )!;

      final verifier = ConfigSignatureVerifier(fixture.trustStore);
      expect(await verifier.verify(manifest), isFalse);
    });

    test('a rotated key verifies while the old one is still trusted', () async {
      final oldKey = await SigningFixture.create();
      final newKey = await SigningFixture.create();
      final trust = ConfigTrustStore(<String, String>{
        SigningFixture.keyId: oldKey.trustKeys[SigningFixture.keyId]!,
        'config-key-2': newKey.trustKeys[SigningFixture.keyId]!,
      });
      final files = <String, List<int>>{'a.json': utf8Bytes('{}')};
      final manifest = ConfigManifest.tryParse(
        utf8Bytes(
          await newKey.signManifest(
            manifestBody(generation: 1, files: files),
            signKeyId: 'config-key-2',
          ),
        ),
      )!;

      expect(await ConfigSignatureVerifier(trust).verify(manifest), isTrue);
    });

    test(
      'key order in the published JSON does not affect the signature',
      () async {
        // This is why JCS exists: the publisher's encoder and ours may disagree
        // on member order, and verification must not care.
        final fixture = await SigningFixture.create();
        final files = <String, List<int>>{'panels.json': utf8Bytes('{"a":1}')};
        final body = manifestBody(generation: 1, files: files);
        final signedText = await fixture.signManifest(body);

        final reordered = <String, dynamic>{};
        for (final key in body.keys.toList().reversed) {
          reordered[key] = body[key];
        }
        reordered['signature'] = (jsonDecode(signedText) as Map)['signature'];

        final manifest = ConfigManifest.tryParse(
          utf8Bytes(jsonEncode(reordered)),
        )!;

        expect(
          await ConfigSignatureVerifier(fixture.trustStore).verify(manifest),
          isTrue,
        );
      },
    );
  });

  group('key parsing', () {
    test('rejects a key that is not 32 raw bytes', () {
      expect(
        () => ConfigTrustStore(<String, String>{
          'bad': base64Encode(<int>[1, 2, 3]),
        }),
        throwsA(isA<ConfigException>()),
      );
    });

    test('accepts a 32-byte key', () {
      final store = ConfigTrustStore(<String, String>{
        'ok': base64Encode(List<int>.filled(32, 7)),
      });
      expect(store.knows('ok'), isTrue);
      expect(store.keyIds, contains('ok'));
    });
  });
}
