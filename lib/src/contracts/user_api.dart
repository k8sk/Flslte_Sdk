import '../models/user_info.dart';
import '../models/user_preferences.dart';
import '../models/user_stat.dart';

/// Account data, preferences and session management.
abstract interface class UserApi {
  Future<UserInfo> getInfo();

  /// Dashboard counters.
  Future<UserStat> getStat();

  /// Whether the stored access token is still accepted by the panel.
  ///
  /// Never throws for an expired or missing token; returns `false` instead so
  /// callers can use it as a startup gate.
  Future<bool> validateToken();

  Future<void> updatePreferences(UserPreferences preferences);

  /// Changes the password.
  ///
  /// The panel invalidates other sessions; the host decides whether to keep the
  /// current token.
  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  });

  /// Rotates the subscription token and returns the new subscription URL.
  Future<String> resetSubscriptionToken();

  /// Lists active sessions. Returns an empty list when the panel does not
  /// expose sessions.
  Future<List<UserSession>> getSessions();

  /// Revokes one session. [sessionId] comes from [UserSession.id].
  Future<void> removeSession(String sessionId);

  /// Moves commission balance into the wallet. [amountCents] is required.
  Future<void> transferCommissionToBalance({required int amountCents});

  /// Redeems a gift-card code against the signed-in account.
  ///
  /// Both panels answer `{data: true}` on success and can answer HTTP 200 with
  /// `{data: false, message}` for an invalid, expired or already-used code;
  /// such a reply throws `ApiException` with the panel's message rather than
  /// reporting success. The endpoint changes account state, so it is never
  /// retried.
  Future<void> redeemGiftCard({required String code});

  /// V2Board only. Throws `UnsupportedOperationException` on XBoard.
  Future<void> unbindTelegram();
}
