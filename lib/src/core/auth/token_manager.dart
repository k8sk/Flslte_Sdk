import 'dart:async';

import '../config/error_messages.dart';
import '../error/flslte_exception.dart';
import '../logging/sdk_logger.dart';
import 'auth_state.dart';
import 'token_store.dart';

/// Owns the access token and broadcasts authentication transitions.
///
/// The token is cached in memory after the first read so that request
/// interceptors stay synchronous in the common path.
class TokenManager {
  TokenManager({
    required TokenStore store,
    required SdkLogger logger,
    SdkErrorMessages messages = const SdkErrorMessages(),
  }) : _store = store,
       _logger = logger,
       _messages = messages;

  final TokenStore _store;
  final SdkLogger _logger;
  final SdkErrorMessages _messages;

  final StreamController<AuthState> _stateController =
      StreamController<AuthState>.broadcast();

  String? _cachedToken;
  Future<void>? _primeFuture;
  AuthState _state = AuthState.unauthenticated;

  Stream<AuthState> get authStateStream => _stateController.stream;

  AuthState get state => _state;

  bool get isAuthenticated => _state.isAuthenticated;

  /// Token currently held in memory. `null` before [prime] or after [clear].
  String? get cachedToken => _cachedToken;

  /// Loads the persisted token once. Safe to call repeatedly.
  ///
  /// The in-flight future is memoised so concurrent callers await the same
  /// read instead of observing a half-initialised cache.
  Future<void> prime() => _primeFuture ??= _prime();

  Future<void> _prime() async {
    try {
      _cachedToken = await _store.read();
    } catch (error, stackTrace) {
      // A store may throw an Error (a missing platform channel surfaces as a
      // StateError), so catching only Exception would leave the failed future
      // memoised and every later read would rethrow forever.
      _logger.error('failed to read access token', error, stackTrace);
      _cachedToken = null;
      _primeFuture = null;
    }
    _emit(
      _cachedToken == null
          ? AuthState.unauthenticated
          : AuthState.authenticated,
    );
  }

  /// Stores [token] and marks the session authenticated.
  ///
  /// The store is written first: a persistence failure must not leave the
  /// in-memory token claiming a session the next launch cannot restore. A
  /// rejected token raises [ConfigException], a failed write [AuthException].
  Future<void> save(String token) async {
    final normalized = token.trim();
    if (normalized.isEmpty) {
      throw ConfigException(_messages.emptyAccessToken);
    }
    try {
      await _store.write(normalized);
    } on FlslteException {
      rethrow;
    } catch (error, stackTrace) {
      _logger.error('failed to persist access token', error, stackTrace);
      throw AuthException(_messages.tokenWriteFailed);
    }
    _cachedToken = normalized;
    _primeFuture ??= Future<void>.value();
    _emit(AuthState.authenticated);
  }

  /// Reads the token, priming the store on first access.
  Future<String?> read() async {
    await prime();
    return _cachedToken;
  }

  Future<bool> hasToken() async {
    final token = await read();
    return token != null;
  }

  /// Removes the token from memory and storage.
  ///
  /// Called by the host on logout; the SDK never calls this implicitly.
  /// A storage failure still clears the in-memory token so the process stops
  /// sending a credential the user asked to discard.
  Future<void> clear() async {
    _cachedToken = null;
    _primeFuture ??= Future<void>.value();
    _emit(AuthState.unauthenticated);
    await _store.clear();
  }

  Future<void> dispose() async {
    await _stateController.close();
  }

  void _emit(AuthState next) {
    if (_state == next) {
      return;
    }
    _state = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }
}
