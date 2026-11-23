import '../../../contracts/app_config_api.dart';
import '../../../models/app_config.dart';
import '../../panel_context.dart';

/// Site configuration endpoints of XBoard.
class XboardAppConfigApi implements AppConfigApi {
  const XboardAppConfigApi(this._context);

  final PanelContext _context;

  @override
  Future<AppConfig> getPublicConfig() async {
    final payload = await _context.getPayload(_context.paths.guestConfig);
    return AppConfig.fromJson(_context.asMap(payload));
  }

  @override
  Future<UserConfig> getUserConfig() async {
    final payload = await _context.getPayload(_context.paths.userConfig);
    return UserConfig.fromJson(_context.asMap(payload));
  }
}
