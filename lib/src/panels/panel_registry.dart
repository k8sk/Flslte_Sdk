import '../core/config/error_messages.dart';
import '../core/error/flslte_exception.dart';
import 'panel_apis.dart';
import 'panel_context.dart';
import 'panel_profile.dart';
import 'panel_type.dart';
import 'v2board/v2board_profile.dart';
import 'xboard/xboard_profile.dart';

/// Resolves the [PanelProfile] for a panel type and builds its API bundle.
///
/// This is the only place that knows about both panels; everything else
/// depends on the abstraction.
abstract final class PanelRegistry {
  static PanelProfile resolve(PanelType type) {
    switch (type) {
      case PanelType.xboard:
        return XboardProfile.profile;
      case PanelType.v2board:
        return V2boardProfile.profile;
    }
  }

  /// Parses [raw] and resolves the matching profile.
  ///
  /// Throws [ConfigException] when the value is not a supported panel.
  static PanelProfile resolveFromString(
    String raw, {
    required SdkErrorMessages messages,
  }) {
    final type = PanelType.parse(raw, messages: messages);
    return resolve(type);
  }

  /// Builds the contract bundle for [type], bound to [context] and [baseUrl].
  static PanelApis createApis({
    required PanelType type,
    required PanelContext context,
    required String baseUrl,
  }) {
    switch (type) {
      case PanelType.xboard:
        return XboardProfile.createApis(context: context, baseUrl: baseUrl);
      case PanelType.v2board:
        return V2boardProfile.createApis(context: context, baseUrl: baseUrl);
    }
  }
}
