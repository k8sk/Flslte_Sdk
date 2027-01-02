import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records how many times the store was touched and can fail a write.
class CountingTokenStore implements TokenStore {
  CountingTokenStore({this.token, this.failWrite = false});

  String? token;
  bool failWrite;
  int reads = 0;
  int writes = 0;
  int clears = 0;

  @override
  TokenSecurity get security => TokenSecurity.platformKeystore;

  @override
  Future<String?> read() async {
    reads++;
    return token;
  }

  @override
  Future<void> write(String value) async {
    writes++;
    if (failWrite) {
      throw StateError('store rejected the write');
    }
    token = value;
  }

  @override
  Future<void> clear() async {
    clears++;
    token = null;
  }
}

/// Throws a platform-channel style Error on the first read, then works.
class RecoveringTokenStore implements TokenStore {
  int reads = 0;

  @override
  TokenSecurity get security => TokenSecurity.platformKeystore;

  @override
  Future<String?> read() async {
    reads++;
    if (reads == 1) {
      throw StateError('platform channel missing');
    }
    return 'stored';
  }

  @override
  Future<void> write(String value) async {}

  @override
  Future<void> clear() async {}
}

SdkLogger get _logger => SdkLogger(const LogConfig());

void main() {
  group('prime', () {
    test('a failed read does not poison the next attempt', () async {
      final store = RecoveringTokenStore();
      final manager = TokenManager(store: store, logger: _logger);

      await manager.prime();
      expect(manager.state, AuthState.unauthenticated);

      await manager.prime();
      expect(store.reads, 2);
      expect(await manager.read(), 'stored');
      expect(manager.state, AuthState.authenticated);
    });

    test('reads the persisted token once', () async {
      final store = CountingTokenStore(token: 'stored');
      final manager = TokenManager(store: store, logger: _logger);

      await manager.prime();
      await manager.prime();

      expect(store.reads, 1);
      expect(manager.cachedToken, 'stored');
      expect(manager.isAuthenticated, isTrue);
    });

    test('concurrent callers share one read', () async {
      final store = CountingTokenStore(token: 'stored');
      final manager = TokenManager(store: store, logger: _logger);

      await Future.wait(<Future<void>>[
        manager.prime(),
        manager.prime(),
        manager.prime(),
      ]);

      expect(store.reads, 1);
      expect(manager.cachedToken, 'stored');
    });

    test('an empty store leaves the session unauthenticated', () async {
      final store = CountingTokenStore();
      final manager = TokenManager(store: store, logger: _logger);

      await manager.prime();

      expect(manager.cachedToken, isNull);
      expect(manager.isAuthenticated, isFalse);
    });
  });

  group('save', () {
    test('writes before caching so a failed write leaves no session', () async {
      final store = CountingTokenStore(failWrite: true);
      final manager = TokenManager(store: store, logger: _logger);

      await expectLater(manager.save('token'), throwsA(isA<AuthException>()));

      expect(manager.cachedToken, isNull);
      expect(manager.isAuthenticated, isFalse);
      expect(store.writes, 1);
    });

    test('trims the token and marks the session authenticated', () async {
      final store = CountingTokenStore();
      final manager = TokenManager(store: store, logger: _logger);

      await manager.save('  token  ');

      expect(store.token, 'token');
      expect(manager.cachedToken, 'token');
      expect(manager.isAuthenticated, isTrue);
    });

    test('rejects an empty token', () async {
      final store = CountingTokenStore();
      final manager = TokenManager(store: store, logger: _logger);

      await expectLater(manager.save('   '), throwsA(isA<ConfigException>()));
      expect(store.writes, 0);
    });

    test('a save before prime does not reread the store', () async {
      final store = CountingTokenStore(token: 'persisted');
      final manager = TokenManager(store: store, logger: _logger);

      await manager.save('fresh');
      await manager.prime();

      expect(store.reads, 0);
      expect(manager.cachedToken, 'fresh');
    });
  });

  group('clear', () {
    test('drops the in-memory token before the store is cleared', () async {
      final store = CountingTokenStore(token: 'stored');
      final manager = TokenManager(store: store, logger: _logger);
      await manager.prime();

      await manager.clear();

      expect(manager.cachedToken, isNull);
      expect(manager.isAuthenticated, isFalse);
      expect(store.clears, 1);
    });
  });

  group('state stream', () {
    test('emits only on a real transition', () async {
      final store = CountingTokenStore();
      final manager = TokenManager(store: store, logger: _logger);
      final states = <AuthState>[];
      final subscription = manager.authStateStream.listen(states.add);

      await manager.save('a');
      await manager.save('b');
      await manager.clear();
      await manager.clear();
      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();

      expect(states, <AuthState>[
        AuthState.authenticated,
        AuthState.unauthenticated,
      ]);
    });
  });

  group('MemoryTokenStore', () {
    test(
      'reports memory-only protection and keeps no token after clear',
      () async {
        final store = MemoryTokenStore();
        expect(store.security, TokenSecurity.memoryOnly);

        await store.write('token');
        expect(await store.read(), 'token');

        await store.clear();
        expect(await store.read(), isNull);
      },
    );
  });
}
