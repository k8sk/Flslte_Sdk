import 'dart:convert';
import 'dart:io';

import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

/// Paths each panel actually serves, generated from the panel backends by
/// `tool/sync_routes.dart`.
///
/// A path the SDK calls but that is missing from this manifest is a request the
/// panel would 404. Regenerate the manifest whenever a panel upgrade changes its
/// routes:
///
/// ```bash
/// dart run tool/sync_routes.dart --xboard <dir> --v2board <dir>
/// ```
Map<String, Set<String>> _loadRoutes() {
  final file = File('test/panels/panel_routes.json');
  if (!file.existsSync()) {
    fail('Missing ${file.path}; run tool/sync_routes.dart to generate it');
  }
  final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return <String, Set<String>>{
    for (final panel in <String>['xboard', 'v2board'])
      panel: _flatten(decoded[panel] as Map<String, dynamic>),
  };
}

Set<String> _flatten(Map<String, dynamic> byMethod) => <String>{
  for (final paths in byMethod.values)
    for (final path in (paths as List<dynamic>).cast<String>()) path,
};

/// Every path the SDK can send, per panel.
Set<String> _pathsOf(ApiPaths paths) => <String>{
  paths.guestConfig,
  paths.authLogin,
  paths.authRegister,
  paths.authForget,
  paths.authQuickLoginUrl,
  paths.authSendEmailCode,
  paths.userInfo,
  paths.userStat,
  paths.userSubscribe,
  paths.userUpdate,
  paths.userChangePassword,
  paths.userResetSecurity,
  paths.userTransfer,
  paths.userSessions,
  paths.userRemoveSession,
  ?paths.userUnbindTelegram,
  paths.userConfig,
  paths.planFetch,
  paths.orderFetch,
  paths.orderDetail,
  paths.orderSave,
  paths.orderCheckout,
  paths.orderCheck,
  paths.orderCancel,
  paths.orderPaymentMethods,
  paths.couponCheck,
  paths.inviteFetch,
  paths.inviteSave,
  paths.inviteDetails,
  paths.noticeFetch,
  paths.ticketFetch,
  paths.ticketSave,
  paths.ticketReply,
  paths.ticketClose,
  paths.ticketWithdraw,
  paths.knowledgeFetch,
  paths.trafficLog,
  ?paths.userNewPeriod,
};

void main() {
  final routes = _loadRoutes();

  group('xboard endpoints', () {
    final served = routes['xboard']!;

    test('every path the SDK calls is served by XBoard', () {
      final missing = _pathsOf(
        XboardProfile.paths,
      ).where((path) => !served.contains(path)).toList();
      expect(missing, isEmpty, reason: 'not served by the panel: $missing');
    });

    test('every public path is a real route', () {
      final unknown = XboardProfile.paths.publicPaths
          .where((path) => !served.contains(path))
          .toList();
      expect(unknown, isEmpty, reason: 'unknown public paths: $unknown');
    });

    test('no public path needs authentication', () {
      final protected = XboardProfile.paths.publicPaths
          .where((path) => path.startsWith('/api/v1/user/'))
          .toList();
      expect(
        protected,
        isEmpty,
        reason: 'user paths marked public: $protected',
      );
    });
  });

  group('v2board endpoints', () {
    final served = routes['v2board']!;

    test('every path the SDK calls is served by V2Board', () {
      final missing = _pathsOf(
        V2boardProfile.paths,
      ).where((path) => !served.contains(path)).toList();
      expect(missing, isEmpty, reason: 'not served by the panel: $missing');
    });

    test('every public path is a real route', () {
      final unknown = V2boardProfile.paths.publicPaths
          .where((path) => !served.contains(path))
          .toList();
      expect(unknown, isEmpty, reason: 'unknown public paths: $unknown');
    });

    test('no public path needs authentication', () {
      final protected = V2boardProfile.paths.publicPaths
          .where((path) => path.startsWith('/api/v1/user/'))
          .toList();
      expect(
        protected,
        isEmpty,
        reason: 'user paths marked public: $protected',
      );
    });
  });

  group('capabilities match the endpoints', () {
    test('newPeriod is advertised exactly when a path exists', () {
      expect(XboardProfile.capabilities.supportsNewPeriod, isFalse);
      expect(XboardProfile.paths.userNewPeriod, isNull);

      expect(V2boardProfile.capabilities.supportsNewPeriod, isTrue);
      expect(V2boardProfile.paths.userNewPeriod, isNotNull);
    });

    test('deposit is advertised exactly where the panel supports it', () {
      expect(XboardProfile.capabilities.supportsDeposit, isFalse);
      expect(V2boardProfile.capabilities.supportsDeposit, isTrue);
      expect(routes['v2board']!, contains('/api/v1/user/order/save'));
    });

    test('telegram unbind is advertised only where the endpoint exists', () {
      expect(XboardProfile.capabilities.supportsTelegramUnbind, isFalse);
      expect(XboardProfile.paths.userUnbindTelegram, isNull);

      expect(V2boardProfile.capabilities.supportsTelegramUnbind, isTrue);
      expect(routes['v2board']!, contains('/api/v1/user/unbindTelegram'));
      expect(routes['xboard']!, isNot(contains('/api/v1/user/unbindTelegram')));
    });

    test('gift card endpoints exist upstream but are never advertised', () {
      // The SDK does not wrap gift-card/*, so no host should build UI for it.
      expect(XboardProfile.capabilities.supportsGiftCard, isFalse);
      expect(V2boardProfile.capabilities.supportsGiftCard, isFalse);
      expect(
        routes['xboard']!.any((path) => path.contains('gift-card')),
        isTrue,
        reason: 'the manifest should still record the upstream xboard routes',
      );
      expect(
        routes['v2board']!.any((path) => path.contains('redeemgiftcard')),
        isTrue,
        reason: 'the manifest should still record the upstream v2board route',
      );
    });
  });

  group('manifest sanity', () {
    test('both panels carry the shared authentication routes', () {
      for (final panel in <String>['xboard', 'v2board']) {
        final served = routes[panel]!;
        expect(served, contains('/api/v1/passport/auth/login'));
        expect(served, contains('/api/v1/passport/auth/register'));
        expect(served, contains('/api/v1/guest/comm/config'));
      }
    });

    test('no client panel exposes an admin route', () {
      for (final panel in <String>['xboard', 'v2board']) {
        final admin = routes[panel]!
            .where((path) => path.contains('/admin/'))
            .toList();
        expect(admin, isEmpty, reason: 'admin routes leaked: $admin');
      }
    });
  });
}
