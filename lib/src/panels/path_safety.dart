import '../core/network/retry_safety.dart';
import 'api_paths.dart';

/// Retry classification for every path a panel can send.
///
/// Built from the [ApiPaths] getters rather than from path literals, so the
/// table cannot drift from the endpoint inventory and the architecture rule
/// that URL strings live only in the path classes keeps holding.
///
/// The reasoning behind each entry is in `docs/phase0/RETRY_SAFETY.md`. The
/// guard test `test/panels/path_safety_test.dart` fails when a getter has no
/// entry, so a new endpoint cannot ship unclassified.
Map<String, RetrySafety> buildPathSafety(ApiPaths paths) {
  final safety = <String, RetrySafety>{
    // Guest configuration: read-only.
    paths.guestConfig: RetrySafety.safe,

    // Authentication: every call has a side effect or a one-shot credential.
    paths.authLogin: RetrySafety.never,
    paths.authRegister: RetrySafety.never,
    paths.authForget: RetrySafety.never,
    paths.authQuickLoginUrl: RetrySafety.never,
    paths.authSendEmailCode: RetrySafety.never,

    // Account reads.
    paths.userInfo: RetrySafety.safe,
    paths.userStat: RetrySafety.safe,
    paths.userSubscribe: RetrySafety.safe,
    paths.userSessions: RetrySafety.safe,
    paths.userConfig: RetrySafety.safe,
    paths.trafficLog: RetrySafety.safe,

    // Account writes.
    paths.userUpdate: RetrySafety.safe, // absolute values, same result
    paths.userChangePassword: RetrySafety.never, // old password becomes stale
    paths.userResetSecurity: RetrySafety.never, // GET but rotates the token
    paths.userTransfer: RetrySafety.never, // money movement
    paths.userRemoveSession: RetrySafety.safe, // delete is idempotent
    // Plans and orders.
    paths.planFetch: RetrySafety.safe,
    paths.orderFetch: RetrySafety.safe,
    paths.orderDetail: RetrySafety.safe,
    paths.orderSave: RetrySafety.never, // creates an order
    paths.orderCheckout: RetrySafety.never, // initiates payment
    paths.orderCheck: RetrySafety.safe,
    paths.orderCancel: RetrySafety.safe, // terminal state
    paths.orderPaymentMethods: RetrySafety.safe,

    // Coupons: validation reads only; redemption happens in order/save.
    paths.couponCheck: RetrySafety.safe,

    // Gift cards: redeeming changes state, so a retry could double-redeem.
    paths.giftCardRedeem: RetrySafety.never,

    // Invitations.
    paths.inviteFetch: RetrySafety.safe,
    paths.inviteSave: RetrySafety.never, // GET but mints a new code
    paths.inviteDetails: RetrySafety.safe,

    // Notices and knowledge base.
    paths.noticeFetch: RetrySafety.safe,
    paths.knowledgeFetch: RetrySafety.safe,

    // Tickets.
    paths.ticketFetch: RetrySafety.safe,
    paths.ticketSave: RetrySafety.never, // duplicates the ticket
    paths.ticketReply: RetrySafety.never, // duplicates the reply
    paths.ticketClose: RetrySafety.safe, // terminal state
    paths.ticketWithdraw: RetrySafety.never, // money leaves the account
  };

  final unbind = paths.userUnbindTelegram;
  if (unbind != null) {
    // Terminal state: removing an absent binding has no extra effect.
    safety[unbind] = RetrySafety.safe;
  }
  final newPeriod = paths.userNewPeriod;
  if (newPeriod != null) {
    safety[newPeriod] = RetrySafety.never; // creates a renewal order
  }
  return safety;
}

/// Safety for [path] on [paths], failing closed for an unclassified endpoint.
RetrySafety safetyOfPath(ApiPaths paths, String path) =>
    buildPathSafety(paths)[path] ?? RetrySafety.unknown;
