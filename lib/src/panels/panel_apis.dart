import '../contracts/app_config_api.dart';
import '../contracts/auth_api.dart';
import '../contracts/coupon_api.dart';
import '../contracts/invite_api.dart';
import '../contracts/knowledge_api.dart';
import '../contracts/notice_api.dart';
import '../contracts/order_api.dart';
import '../contracts/plan_api.dart';
import '../contracts/subscription_api.dart';
import '../contracts/ticket_api.dart';
import '../contracts/user_api.dart';

/// Contract implementations produced for one panel.
///
/// The SDK facade exposes these directly; there is no adapter or mapping layer
/// between a panel implementation and its contract.
class PanelApis {
  const PanelApis({
    required this.auth,
    required this.user,
    required this.subscription,
    required this.plan,
    required this.order,
    required this.ticket,
    required this.coupon,
    required this.invite,
    required this.notice,
    required this.knowledge,
    required this.appConfig,
  });

  final AuthApi auth;
  final UserApi user;
  final SubscriptionApi subscription;
  final PlanApi plan;
  final OrderApi order;
  final TicketApi ticket;
  final CouponApi coupon;
  final InviteApi invite;
  final NoticeApi notice;
  final KnowledgeApi knowledge;
  final AppConfigApi appConfig;
}
