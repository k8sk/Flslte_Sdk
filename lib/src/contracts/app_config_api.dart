import '../models/app_config.dart';

/// Site configuration exposed before and after authentication.
abstract interface class AppConfigApi {
  /// Public configuration used to render the login and register forms.
  Future<AppConfig> getPublicConfig();

  /// Runtime switches used by the authenticated shell.
  Future<UserConfig> getUserConfig();
}
