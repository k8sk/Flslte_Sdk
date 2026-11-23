/// Log verbosity used by [SdkLogger].
enum SdkLogLevel {
  none,
  error,
  warning,
  info,
  debug;

  bool allows(SdkLogLevel other) => index >= other.index;
}

/// Controls whether and how the SDK writes diagnostics.
class LogConfig {
  const LogConfig({this.level = SdkLogLevel.none, this.usePrint = false});

  const LogConfig.debug({this.usePrint = true}) : level = SdkLogLevel.debug;

  final SdkLogLevel level;

  /// When `true`, logs go through `print` instead of `dart:developer`.
  /// Intended for hosts that capture stdout; production hosts should
  /// forward to `dart:developer` so the tag is preserved.
  final bool usePrint;

  bool get isEnabled => level != SdkLogLevel.none;

  LogConfig copyWith({SdkLogLevel? level, bool? usePrint}) => LogConfig(
    level: level ?? this.level,
    usePrint: usePrint ?? this.usePrint,
  );
}
