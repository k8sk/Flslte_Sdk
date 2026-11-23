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

  /// V2Board only. Throws `UnsupportedOperationException` on XBoard.
  Future<void> unbindTelegram();
}
