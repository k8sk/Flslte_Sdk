import '../../core/auth/auth_state.dart';
import '../../core/config/constants/business_constants.dart';
import '../../core/config/constants/price_format.dart';
import '../../core/response/envelope_parser.dart';
import '../api_paths.dart';
import '../panel_apis.dart';
import '../panel_context.dart';
import '../panel_profile.dart';
import '../panel_type.dart';
import 'apis/xboard_app_config_api.dart';
import 'apis/xboard_auth_api.dart';
import 'apis/xboard_coupon_api.dart';
import 'apis/xboard_invite_api.dart';
import 'apis/xboard_knowledge_api.dart';
import 'apis/xboard_notice_api.dart';
import 'apis/xboard_order_api.dart';
import 'apis/xboard_plan_api.dart';
import 'apis/xboard_subscription_api.dart';
import 'apis/xboard_ticket_api.dart';
import 'apis/xboard_user_api.dart';
import 'xboard_envelope_parser.dart';
import 'xboard_paths.dart';

/// Panel definition for XBoard.
///
/// XBoard authenticates with a Sanctum token sent as
/// `Authorization: Bearer <token>`, wraps every reply in
/// `{status, message, data, error}` and serialises plan prices in cents
/// (its plan resource multiplies the stored decimal price by 100).
abstract final class XboardProfile {
  static const PanelType type = PanelType.xboard;
  static const ApiPaths paths = XboardPaths();
  static const EnvelopeParser parser = XboardEnvelopeParser();
  static const AuthHeaderStyle headerStyle = AuthHeaderStyle.bearer;
  static const PriceFormat priceFormat = PriceFormat.cents;
  static const String inviteLinkTemplate = InviteLinkTemplate.xboard;

  static const PanelCapabilities capabilities = PanelCapabilities(
    supportsDeposit: false,
    supportsAutoRenewal: false,
    supportsTelegramUnbind: false,
    supportsNewPeriod: false,
    exposesOnlineDevices: false,
    exposesSessionList: true,
    supportsGiftCard: false,
    noticePageSize: 5,
  );

  static const PanelProfile profile = PanelProfile(
    type: type,
    paths: paths,
    headerStyle: headerStyle,
    parser: parser,
    priceFormat: priceFormat,
    inviteLinkTemplate: inviteLinkTemplate,
    capabilities: capabilities,
  );

  /// Builds the contract bundle bound to [context] and [baseUrl].
  static PanelApis createApis({
    required PanelContext context,
    required String baseUrl,
  }) => PanelApis(
    auth: XboardAuthApi(context),
    user: XboardUserApi(context),
    subscription: XboardSubscriptionApi(context),
    plan: XboardPlanApi(context),
    order: XboardOrderApi(context),
    ticket: XboardTicketApi(context),
    coupon: XboardCouponApi(context),
    invite: XboardInviteApi(
      context: context,
      baseUrl: baseUrl,
      linkTemplate: inviteLinkTemplate,
    ),
    notice: XboardNoticeApi(context),
    knowledge: XboardKnowledgeApi(context),
    appConfig: XboardAppConfigApi(context),
  );
}
