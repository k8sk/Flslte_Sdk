import 'package:shared_preferences/shared_preferences.dart';

import '../config/constants/storage_keys.dart';
import '../config/error_messages.dart';
import '../error/flslte_exception.dart';
import '../logging/sdk_logger.dart';
import 'token_security.dart';

/// Persistence backend for the access token.
///
/// Implementations must treat the token as a secret: never log it, never write
/// it outside the platform's private application storage. A host that needs
/// [TokenSecurity.platformKeystore] supplies its own implementation through
/// `FlslteSDK.initialize(tokenStore:)`.
abstract interface class TokenStore {
  /// Protection level this backend provides.
  TokenSecurity get security;

  Future<String?> read();

  /// Persists [token]. Throws when the write did not take effect so a caller
  /// never believes a session survives a restart when it does not.
  ///
  /// A host implementation should throw a [FlslteException] subclass so callers
  /// can distinguish it from a programming error.
  Future<void> write(String token);

  Future<void> clear();
}

/// Keeps the token in memory only. Used for tests and ephemeral sessions.
class MemoryTokenStore implements TokenStore {
  String? _token;

  @override
  TokenSecurity get security => TokenSecurity.memoryOnly;

  @override
  Future<String?> read() async => _token;

  @override
  Future<void> write(String token) async => _token = token;

  @override
  Future<void> clear() async => _token = null;
}

/// Persists the token with `shared_preferences`.
///
/// The value lands as plaintext inside the app sandbox: readable on a rooted
/// device and, on older Android releases, through backup extraction. Provided
/// as a fallback so the SDK works without a platform plugin; production hosts
/// should inject a keystore-backed [TokenStore].
class PrefsTokenStore implements TokenStore {
  PrefsTokenStore(this._logger, {SdkErrorMessages? messages})
    : _messages = messages ?? const SdkErrorMessages();

  final SdkLogger _logger;
  final SdkErrorMessages _messages;

  @override
  TokenSecurity get security => TokenSecurity.plaintext;

  @override
  Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(StorageKeys.accessToken);
    return token == null || token.isEmpty ? null : token;
  }

  @override
  Future<void> write(String token) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = await prefs.setString(StorageKeys.accessToken, token);
    if (!stored) {
      throw AuthException(_messages.tokenWriteFailed);
    }
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    final removed = await prefs.remove(StorageKeys.accessToken);
    if (!removed) {
      _logger.debug('access token was not present during clear');
    }
  }
}
