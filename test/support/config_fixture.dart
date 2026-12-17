import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flslte_sdk/flslte_sdk.dart';

/// A real Ed25519 key pair plus the helper that signs and serves manifests.
///
/// Tests use genuine signatures and genuine SHA-256 so a broken canonicaliser
/// or digest shows up as a failed verification rather than passing a mock.
class SigningFixture {
  SigningFixture._(this._keyPair, this._publicBase64);

  static const String keyId = 'config-key-1';

  final SimpleKeyPair _keyPair;
  final String _publicBase64;

  /// `key_id` to base64 public key, for [ConfigTrustStore].
  Map<String, String> get trustKeys => <String, String>{keyId: _publicBase64};

  ConfigTrustStore get trustStore => ConfigTrustStore(trustKeys);

  static Future<SigningFixture> create() async {
    final keyPair = await Ed25519().newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    return SigningFixture._(keyPair, base64Encode(publicKey.bytes));
  }

  /// Signs [body] (a manifest without `signature`) and returns the full
  /// manifest JSON text with the signature attached.
  Future<String> signManifest(
    Map<String, dynamic> body, {
    String algorithm = 'Ed25519',
    String signKeyId = keyId,
  }) async {
    final canonical = Jcs.canonicalBytes(body);
    final signature = await Ed25519().sign(canonical, keyPair: _keyPair);
    final signed = Map<String, dynamic>.of(body)
      ..['signature'] = <String, dynamic>{
        'algorithm': algorithm,
        'key_id': signKeyId,
        'value': base64Encode(signature.bytes),
      };
    return jsonEncode(signed);
  }
}

/// Builds a manifest body with one file and its SHA-256 already computed.
Map<String, dynamic> manifestBody({
  required int generation,
  required Map<String, List<int>> files,
  String? releaseId,
  int schemaVersion = 1,
  String? expiresAt,
  bool required = true,
}) => <String, dynamic>{
  'schema_version': schemaVersion,
  'generation': generation,
  'release_id': releaseId ?? 'test-$generation',
  'published_at': '2026-01-01T00:00:00Z',
  'expires_at': ?expiresAt,
  'files': <String, dynamic>{
    for (final entry in files.entries)
      entry.key: <String, dynamic>{
        'version': 1,
        'sha256': sha256Hex(entry.value),
        'required': required,
      },
  },
};

/// A fetcher backed by an in-memory URL map.
ConfigFetcher mapFetcher(Map<String, List<int>> urls) {
  return (String url) async {
    final body = urls[url];
    if (body == null) {
      throw StateError('404 $url');
    }
    return body;
  };
}

List<int> utf8Bytes(String text) => utf8.encode(text);
