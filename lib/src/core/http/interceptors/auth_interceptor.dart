import 'package:dio/dio.dart';

import '../../auth/auth_state.dart';
import '../../auth/token_manager.dart';
import '../../config/constants/http_constants.dart';

/// Injects the access token on protected requests.
///
/// The header shape is fixed by the panel through [AuthHeaderStyle]; the
/// interceptor never inspects the token content.
///
/// When [origin] is set the interceptor only acts on requests addressed to that
/// origin. That matters for a host-owned Dio, whose instance also serves the
/// host's own traffic: without the guard the SDK would attach the panel token to
/// unrelated requests.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required TokenManager tokenManager,
    required AuthHeaderStyle headerStyle,
    required Set<String> publicPaths,
    String? origin,
  }) : _tokenManager = tokenManager,
       _headerStyle = headerStyle,
       _publicPaths = publicPaths,
       _origin = origin;

  final TokenManager _tokenManager;
  final AuthHeaderStyle _headerStyle;
  final Set<String> _publicPaths;
  final String? _origin;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!_belongs(options) || _isPublic(options)) {
      options.headers.remove(HttpConstants.headerAuthorization);
      handler.next(options);
      return;
    }
    final token = _tokenManager.cachedToken;
    if (token == null) {
      options.headers.remove(HttpConstants.headerAuthorization);
    } else {
      options.headers[HttpConstants.headerAuthorization] = _headerStyle.format(
        token,
      );
    }
    handler.next(options);
  }

  /// Matches the declared public paths against the path Dio ends up with.
  ///
  /// Requests may arrive with an absolute URL, in which case `options.path` is
  /// the full address rather than the panel-relative path.
  bool _isPublic(RequestOptions options) {
    if (_publicPaths.contains(options.path)) {
      return true;
    }
    final uri = Uri.tryParse(options.path);
    if (uri == null || !uri.hasScheme) {
      return false;
    }
    return _publicPaths.contains(uri.path);
  }

  bool _belongs(RequestOptions options) {
    final origin = _origin;
    if (origin == null) {
      return true;
    }
    return options.uri.toString().startsWith(origin);
  }
}
