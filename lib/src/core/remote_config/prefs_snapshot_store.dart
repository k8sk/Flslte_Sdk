import 'package:shared_preferences/shared_preferences.dart';

import '../config/constants/storage_keys.dart';
import '../error/flslte_exception.dart';
import 'config_snapshot.dart';

/// Stores a complete verified snapshot as one preference value.
class PrefsSnapshotStore implements ConfigSnapshotStore {
  /// Stores snapshots through [preferences] or the platform default.
  PrefsSnapshotStore({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;
  static const SnapshotCodec _codec = SnapshotCodec();

  @override
  Future<int> readAcceptedGeneration() async {
    final encoded = await _preferences.getString(
      StorageKeys.remoteConfigSnapshot,
    );
    return encoded == null ? 0 : _codec.decodeGeneration(encoded) ?? 0;
  }

  @override
  Future<Map<String, List<int>>?> readCommitted() async {
    final encoded = await _preferences.getString(
      StorageKeys.remoteConfigSnapshot,
    );
    return encoded == null ? null : _codec.decodeFiles(encoded);
  }

  @override
  Future<String?> readEncodedSnapshot() =>
      _preferences.getString(StorageKeys.remoteConfigSnapshot);

  @override
  Future<void> commit(String encodedSnapshot, int generation) async {
    if (_codec.decodeGeneration(encodedSnapshot) != generation) {
      throw const ConfigException('Snapshot generation does not match payload');
    }
    await _preferences.setString(
      StorageKeys.remoteConfigSnapshot,
      encodedSnapshot,
    );
  }

  @override
  Future<void> clear() => _preferences.remove(StorageKeys.remoteConfigSnapshot);
}
