import 'package:dio/dio.dart';

import '../../network/endpoint_origin.dart';

/// Marker for the interceptors the SDK installs on a Dio.
///
/// `InterceptorInstaller` recognises SDK interceptors through it, which is
/// what lets a new installation replace a stale set and a disposal remove
/// exactly what its own instance added. Declared as a mixin on `Interceptor`
/// so that an `is` check promotes the element to a type carrying [origins].
mixin SdkInterceptor on Interceptor {
  /// Origins the interceptor acts on; `null` means it acts on every request.
  ///
  /// Several are allowed because a panel cluster may answer on more than one
  /// address, and each must be authorised individually.
  Set<EndpointOrigin>? get origins;

  /// Supplies an allowlist that changes with a verified endpoint snapshot.
  Set<EndpointOrigin>? Function()? get originsProvider => null;

  /// The origins as their string form, for the installer's bookkeeping.
  String? get origin => origins?.map((e) => e.toString()).toSet().join(',');

  /// True when [options] targets an authorised origin.
  ///
  /// Compares the parsed scheme, host and port. A prefix test would accept
  /// `panel.example.evil.com` for `panel.example`, which is how a token leaks.
  bool belongs(RequestOptions options) {
    final allowed = originsProvider?.call() ?? origins;
    if (allowed == null) {
      return true;
    }
    return allowed.any((e) => e.matches(options.uri));
  }
}
