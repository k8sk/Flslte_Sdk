import '../core/auth/auth_state.dart';
import '../core/config/constants/price_format.dart';
import '../core/response/envelope_parser.dart';
import 'api_paths.dart';
import 'panel_type.dart';

/// Everything that differs between panels, in one value object.
///
/// Adding a panel means adding one profile plus its API implementations; the
/// registry and the SDK facade stay untouched.
class PanelProfile {
  const PanelProfile({
    required this.type,
    required this.paths,
    required this.headerStyle,
    required this.parser,
    required this.priceFormat,
    required this.inviteLinkTemplate,
    required this.capabilities,
  });

  final PanelType type;
  final ApiPaths paths;
  final AuthHeaderStyle headerStyle;
  final EnvelopeParser parser;
  final PriceFormat priceFormat;

  /// Template with `{baseUrl}` and `{code}` placeholders.
  final String inviteLinkTemplate;

  final PanelCapabilities capabilities;
}

/// Optional behaviour advertised by a panel.
///
/// Hosts use these flags to hide unsupported UI instead of catching
/// `UnsupportedOperationException` at runtime.
class PanelCapabilities {
  const PanelCapabilities({
    required this.supportsDeposit,
    required this.supportsAutoRenewal,
    required this.supportsTelegramUnbind,
    required this.supportsNewPeriod,
    required this.exposesOnlineDevices,
    required this.exposesSessionList,
    required this.supportsGiftCard,
    required this.noticePageSize,
  });

  /// Wallet top-up through `order/save` with `plan_id = 0`.
  final bool supportsDeposit;

  /// `auto_renewal` preference on the profile update endpoint.
  final bool supportsAutoRenewal;

  /// Dedicated Telegram unbind endpoint.
  final bool supportsTelegramUnbind;

  /// Renewal of an exhausted subscription.
  final bool supportsNewPeriod;

  /// `alive_ip` in the subscription payload.
  final bool exposesOnlineDevices;

  /// `/user/getActiveSession` is implemented.
  final bool exposesSessionList;

  /// `false` on both panels: the gift-card endpoints exist upstream but the
  /// SDK does not wrap them, so a host must not expose gift-card UI.
  final bool supportsGiftCard;

  /// Fixed page size, or `null` when the client may choose.
  final int? noticePageSize;
}
