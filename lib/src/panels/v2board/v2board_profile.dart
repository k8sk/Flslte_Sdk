import '../../core/auth/auth_state.dart';
import '../../core/config/constants/business_constants.dart';
import '../../core/config/constants/price_format.dart';
import '../../core/response/envelope_parser.dart';
import '../api_paths.dart';
import '../panel_apis.dart';
import '../panel_context.dart';
import '../panel_profile.dart';
import '../panel_type.dart';
import 'apis/v2board_app_config_api.dart';
import 'apis/v2board_auth_api.dart';
import 'apis/v2board_coupon_api.dart';
import 'apis/v2board_invite_api.dart';
import 'apis/v2board_knowledge_api.dart';
import 'apis/v2board_notice_api.dart';
import 'apis/v2board_order_api.dart';
import 'apis/v2board_plan_api.dart';
import 'apis/v2board_subscription_api.dart';
import 'apis/v2board_ticket_api.dart';
import 'apis/v2board_user_api.dart';
import 'v2board_envelope_parser.dart';
import 'v2board_paths.dart';

/// Panel definition for V2Board.
///
/// V2Board authenticates with a raw JWT sent as `Authorization: <token>`,
/// answers `{data: ...}` on success and `{message: ...}` on failure (usually
/// with HTTP 500), and serialises plan prices as integer cents.
abstract final class V2boardProfile {
  static const PanelType type = PanelType.v2board;
  static const ApiPaths paths = V2boardPaths();
  static const EnvelopeParser parser = V2boardEnvelopeParser();
  static const AuthHeaderStyle headerStyle = AuthHeaderStyle.raw;
  static const PriceFormat priceFormat = PriceFormat.cents;
  static const String inviteLinkTemplate = InviteLinkTemplate.v2board;

  static const PanelCapabilities capabilities = PanelCapabilities(
    supportsDeposit: true,
    supportsAutoRenewal: true,
    supportsTelegramUnbind: true,
    supportsNewPeriod: true,
    exposesOnlineDevices: true,
    exposesSessionList: true,
    supportsGiftCard: false,
    noticePageSize: null,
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
    auth: V2boardAuthApi(context),
    user: V2boardUserApi(context),
    subscription: V2boardSubscriptionApi(context),
    plan: V2boardPlanApi(context),
    order: V2boardOrderApi(context),
    ticket: V2boardTicketApi(context),
    coupon: V2boardCouponApi(context),
    invite: V2boardInviteApi(
      context: context,
      baseUrl: baseUrl,
      linkTemplate: inviteLinkTemplate,
    ),
    notice: V2boardNoticeApi(context),
    knowledge: V2boardKnowledgeApi(context),
    appConfig: V2boardAppConfigApi(context),
  );
}
