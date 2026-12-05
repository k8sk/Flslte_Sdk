import '../core/config/error_messages.dart';
import '../core/error/flslte_exception.dart';

/// Panels supported by this SDK.
enum PanelType {
  xboard('xboard'),
  v2board('v2board');

  const PanelType(this.value);

  final String value;

  /// Alternative names that resolve to this panel.
  ///
  /// XiaoV2board is a community fork of V2Board that kept the original name;
  /// it serves the same `/api/v1` contract, so a deployment that writes it in
  /// its configuration still resolves here instead of being rejected. This is
  /// a name alias, not a separate adapter.
  static const Map<String, PanelType> _aliases = <String, PanelType>{
    'xiaov2board': PanelType.v2board,
  };

  /// Parses [raw] case insensitively.
  ///
  /// Throws [ConfigException] for any other value; only these two panels are
  /// supported.
  static PanelType parse(String raw, {SdkErrorMessages? messages}) {
    final normalized = raw.trim().toLowerCase();
    for (final panel in PanelType.values) {
      if (panel.value == normalized) {
        return panel;
      }
    }
    final alias = _aliases[normalized];
    if (alias != null) {
      return alias;
    }
    throw ConfigException(
      messages?.unsupportedPanelType ?? 'unsupported panel',
    );
  }

  bool get isXboard => this == PanelType.xboard;

  bool get isV2board => this == PanelType.v2board;

  @override
  String toString() => value;
}
