import '../../../contracts/user_api.dart';
import '../../../core/config/constants/http_constants.dart';
import '../../../core/config/constants/response_keys.dart';
import '../../../core/error/flslte_exception.dart';
import '../../../core/utils/json_read.dart';
import '../../../models/user_info.dart';
import '../../../models/user_preferences.dart';
import '../../../models/user_stat.dart';
import '../../panel_context.dart';

/// Account endpoints of V2Board.
class V2boardUserApi implements UserApi {
  const V2boardUserApi(this._context);

  final PanelContext _context;

  @override
  Future<UserInfo> getInfo() async {
    final payload = await _context.getPayload(_context.paths.userInfo);
    return UserInfo.fromJson(_context.asMap(payload));
  }

  @override
  Future<UserStat> getStat() async {
    final payload = await _context.getPayload(_context.paths.userStat);
    return UserStat.fromJson(payload);
  }

  @override
  Future<bool> validateToken() async {
    try {
      await _context.getPayload(_context.paths.userInfo);
      return true;
    } on AuthException {
      return false;
    } on ApiException catch (error) {
      if (error.statusCode == HttpConstants.statusUnauthorized ||
          error.statusCode == HttpConstants.statusForbidden) {
        return false;
      }
      rethrow;
    }
  }

  @override
  Future<void> updatePreferences(UserPreferences preferences) async {
    if (preferences.isEmpty) {
      return;
    }
    await _context.postVoid(
      _context.paths.userUpdate,
      body: preferences.toJson(),
    );
  }

  @override
  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    await _context.postVoid(
      _context.paths.userChangePassword,
      body: <String, dynamic>{
        RequestKey.oldPassword: oldPassword,
        RequestKey.newPassword: newPassword,
      },
    );
  }

  @override
  Future<String> resetSubscriptionToken() async {
    final payload = await _context.getPayload(_context.paths.userResetSecurity);
    return _context.requireText(payload);
  }

  /// V2Board returns a map keyed by session GUID.
  @override
  Future<List<UserSession>> getSessions() async {
    final payload = await _context.getPayload(_context.paths.userSessions);
    final sessions = JsonRead.asMap(payload);
    if (sessions == null) {
      return const <UserSession>[];
    }
    return sessions.entries
        .map(
          (entry) => UserSession(
            id: entry.key,
            name: JsonRead.text(
              JsonRead.asMap(entry.value)?[ResponseKey.sessionUserAgent],
            ),
            lastUsedAt: JsonRead.timestamp(
              JsonRead.asMap(entry.value)?[ResponseKey.sessionLoginAt],
            ),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> removeSession(String sessionId) async {
    if (sessionId.trim().isEmpty) {
      throw EnvelopeException(_context.messages.emptyResponse);
    }
    await _context.postVoid(
      _context.paths.userRemoveSession,
      body: <String, dynamic>{RequestKey.sessionId: sessionId},
    );
  }

  @override
  Future<void> transferCommissionToBalance({required int amountCents}) async {
    if (amountCents <= 0) {
      throw ApiException(_context.messages.invalidAmount);
    }
    await _context.postVoid(
      _context.paths.userTransfer,
      body: <String, dynamic>{RequestKey.transferAmount: amountCents},
    );
  }

  @override
  Future<void> redeemGiftCard({required String code}) async {
    await _context.postTrue(
      _context.paths.giftCardRedeem,
      body: <String, dynamic>{RequestKey.giftCard: code.trim()},
    );
  }

  @override
  Future<void> unbindTelegram() async {
    final path = _context.paths.userUnbindTelegram;
    if (path == null) {
      throw UnsupportedOperationException(
        _context.messages.unsupportedOperation,
      );
    }
    await _context.getPayload(path);
  }
}
