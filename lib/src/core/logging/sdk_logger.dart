import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../config/constants/app_constants.dart';
import '../config/log_config.dart';

/// Minimal logger that respects [LogConfig].
///
/// The instance is created by the SDK and passed to collaborators, so the
/// package never relies on static global state.
class SdkLogger {
  SdkLogger(this._config);

  final LogConfig _config;

  void error(String message, [Object? error, StackTrace? stackTrace]) =>
      _write(SdkLogLevel.error, message, error, stackTrace, _errorSeverity);

  void warning(String message, [Object? error, StackTrace? stackTrace]) =>
      _write(SdkLogLevel.warning, message, error, stackTrace, _warningSeverity);

  void info(String message) =>
      _write(SdkLogLevel.info, message, null, null, _infoSeverity);

  void debug(String message) =>
      _write(SdkLogLevel.debug, message, null, null, _debugSeverity);

  static const int _debugSeverity = 500;
  static const int _infoSeverity = 800;
  static const int _warningSeverity = 900;
  static const int _errorSeverity = 1000;

  void _write(
    SdkLogLevel level,
    String message,
    Object? error,
    StackTrace? stackTrace,
    int severity,
  ) {
    if (!_config.level.allows(level)) {
      return;
    }
    final text = error == null ? message : '$message | error: $error';
    if (_config.usePrint) {
      debugPrint('[$_logTag] $text');
      return;
    }
    developer.log(text, name: _logTag, stackTrace: stackTrace, level: severity);
  }

  static const String _logTag = AppConstants.logTag;
}
