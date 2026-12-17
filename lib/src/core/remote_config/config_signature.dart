import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';

import '../error/flslte_exception.dart';
import 'config_manifest.dart';

/// Public keys trusted to sign remote configuration, keyed by `key_id`.
///
/// Rotation works by shipping the new key under a new id and keeping the old
/// one until every deployment has moved, so an older manifest still verifies.
class ConfigTrustStore {
  ConfigTrustStore(Map<String, String> base64Keys)
    : _keys = <String, SimplePublicKey>{
        for (final entry in base64Keys.entries)
          entry.key: SimplePublicKey(
            _decodeKey(entry.value, entry.key),
            type: KeyPairType.ed25519,
          ),
      };

  final Map<String, SimplePublicKey> _keys;

  Iterable<String> get keyIds => _keys.keys;

  bool knows(String keyId) => _keys.containsKey(keyId);

  SimplePublicKey? keyFor(String keyId) => _keys[keyId];

  static List<int> _decodeKey(String base64, String keyId) {
    late final List<int> bytes;
    try {
      bytes = base64Decode(base64.trim());
    } on FormatException {
      throw ConfigException('Config key $keyId is not valid base64');
    }
    if (bytes.length != 32) {
      throw ConfigException('Config key $keyId must contain 32 bytes');
    }
    return bytes;
  }
}

/// Verifies a manifest's Ed25519 signature over its canonical bytes.
///
/// Only Ed25519 is accepted. An unknown algorithm or key id fails closed rather
/// than falling back to an unsigned path.
class ConfigSignatureVerifier {
  ConfigSignatureVerifier(this._trustStore);

  final ConfigTrustStore _trustStore;

  static const String algorithm = 'Ed25519';

  /// `true` only when the signature is present, well-formed and valid.
  Future<bool> verify(ConfigManifest manifest) async {
    final signature = manifest.signature;
    if (signature == null || signature.algorithm != algorithm) {
      return false;
    }
    final publicKey = _trustStore.keyFor(signature.keyId);
    if (publicKey == null) {
      return false;
    }
    List<int> signatureBytes;
    try {
      signatureBytes = base64Decode(signature.value.trim());
    } on FormatException {
      return false;
    }
    if (signatureBytes.length != 64) {
      return false;
    }
    return Ed25519().verify(
      manifest.signedBytes,
      signature: Signature(signatureBytes, publicKey: publicKey),
    );
  }
}

/// Lower-case hex SHA-256 of [bytes], as manifests record it.
String sha256Hex(List<int> bytes) => crypto.sha256.convert(bytes).toString();
