import 'dart:convert';

import 'config_signature.dart';
import 'config_snapshot.dart';

abstract final class SnapshotAgreement {
  static bool agrees(Iterable<VerifiedSnapshot> peers) {
    final snapshots = peers.toList();
    if (snapshots.length <= 1) {
      return true;
    }
    final first = snapshots.first;
    final fingerprint = _fingerprint(first);
    return snapshots.every(
      (snapshot) =>
          _sameManifest(first, snapshot) &&
          _fingerprint(snapshot) == fingerprint,
    );
  }

  static String _fingerprint(VerifiedSnapshot snapshot) {
    final names = snapshot.files.keys.toList()..sort();
    return names
        .map((name) => '$name:${sha256Hex(snapshot.files[name]!)}')
        .join('|');
  }

  static bool _sameManifest(VerifiedSnapshot left, VerifiedSnapshot right) =>
      base64Encode(left.manifest.signedBytes) ==
      base64Encode(right.manifest.signedBytes);
}
