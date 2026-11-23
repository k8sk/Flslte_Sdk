import '../core/config/error_messages.dart';
import '../core/error/flslte_exception.dart';

/// Panels supported by this SDK.
enum PanelType {
  xboard('xboard'),
  v2board('v2board');

  const PanelType(this.value);

  final String value;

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
    throw ConfigException(
      messages?.unsupportedPanelType ?? 'unsupported panel',
    );
  }

  bool get isXboard => this == PanelType.xboard;

  bool get isV2board => this == PanelType.v2board;

  @override
  String toString() => value;
}
