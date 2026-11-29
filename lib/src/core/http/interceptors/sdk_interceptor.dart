import 'package:dio/dio.dart';

/// Marker for the interceptors the SDK installs on a Dio.
///
/// `InterceptorInstaller` recognises SDK interceptors through it, which is
/// what lets a new installation replace a stale set and a disposal remove
/// exactly what its own instance added. Declared as a mixin on `Interceptor`
/// so that an `is` check promotes the element to a type carrying [origin].
mixin SdkInterceptor on Interceptor {
  /// Origin the interceptor acts on; `null` means it acts on every request.
  String? get origin;
}
