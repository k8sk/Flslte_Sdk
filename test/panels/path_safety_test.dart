import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every path the SDK can send, per panel, read from the `ApiPaths` getters.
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
  paths.giftCardRedeem,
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
  final panels = <String, ApiPaths>{
    'xboard': XboardProfile.paths,
    'v2board': V2boardProfile.paths,
  };

  test('every panel path has a RetrySafety entry', () {
    final missing = <String>[];
    for (final panel in panels.entries) {
      final safety = buildPathSafety(panel.value);
      for (final path in _pathsOf(panel.value)) {
        if (!safety.containsKey(path)) {
          missing.add('${panel.key} $path');
        }
      }
    }
    expect(
      missing,
      isEmpty,
      reason: 'unclassified paths (add them to path_safety.dart): $missing',
    );
  });

  test('no classification entry is dead', () {
    for (final panel in panels.entries) {
      final safety = buildPathSafety(panel.value);
      final live = _pathsOf(panel.value);
      final dead = safety.keys.where((path) => !live.contains(path)).toList();
      expect(dead, isEmpty, reason: '${panel.key} stale entries: $dead');
    }
  });

  test('money and identity endpoints are never retried', () {
    for (final paths in panels.values) {
      final safety = buildPathSafety(paths);
      final dangerous = <RetrySafety?>[
        safety[paths.orderSave],
        safety[paths.orderCheckout],
        safety[paths.userTransfer],
        safety[paths.ticketWithdraw],
        safety[paths.giftCardRedeem],
        safety[paths.authLogin],
        safety[paths.authRegister],
        safety[paths.userChangePassword],
      ];
      for (final value in dangerous) {
        expect(value, RetrySafety.never);
      }
    }
    expect(
      buildPathSafety(V2boardProfile.paths)[V2boardProfile.paths.userNewPeriod],
      RetrySafety.never,
    );
  });

  test('the state-changing GETs are not classified as safe', () {
    // These are GET upstream but rotate a token or mint a new code, so a
    // method-based safety rule would replay them.
    for (final paths in panels.values) {
      final safety = buildPathSafety(paths);
      expect(safety[paths.userResetSecurity], RetrySafety.never);
      expect(safety[paths.inviteSave], RetrySafety.never);
    }
  });

  test('an unknown path fails closed', () {
    expect(
      safetyOfPath(XboardProfile.paths, '/api/v1/user/not-wrapped-yet'),
      RetrySafety.never,
    );
    expect(RetrySafety.unknown.canRetry, isFalse);
  });

  test('both panels agree where they share a path', () {
    final xboard = buildPathSafety(XboardProfile.paths);
    final v2board = buildPathSafety(V2boardProfile.paths);
    for (final entry in xboard.entries) {
      final peer = v2board[entry.key];
      if (peer != null) {
        expect(
          peer,
          entry.value,
          reason: '${entry.key} has two classifications',
        );
      }
    }
  });
}
