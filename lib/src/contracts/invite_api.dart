import '../models/invite.dart';

/// Invitation codes and commission reporting.
abstract interface class InviteApi {
  /// Codes plus the aggregated statistics block.
  Future<InviteSummary> getSummary();

  /// Creates a new invite code and returns the refreshed summary.
  Future<InviteSummary> createCode();

  /// Commission entries, newest first.
  Future<List<CommissionRecord>> getCommissionRecords({
    int page = 1,
    int pageSize = 10,
  });

  /// Builds the register URL that carries an invite code.
  ///
  /// Uses the first active code, or the first code when none is active.
  /// Throws `ApiException` when the user has no codes at all.
  Future<String> buildInviteLink();

  /// Opens a commission withdrawal request.
  ///
  /// The panel models this as a support ticket, so the request shows up in the
  /// ticket list. Availability is gated by `UserConfig.withdrawClosed` and the
  /// accepted methods are listed in `UserConfig.withdrawMethods`.
  Future<void> requestWithdrawal({
    required String method,
    required String account,
  });

  /// Moves commission balance into the wallet.
  ///
  /// Convenience alias for `UserApi.transferCommissionToBalance`; kept here
  /// because the operation belongs to the commission domain.
  Future<void> transferToBalance({required int amountCents});
}
