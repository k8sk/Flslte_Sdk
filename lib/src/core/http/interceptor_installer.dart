import 'package:dio/dio.dart';

import '../logging/sdk_logger.dart';
import 'interceptors/sdk_interceptor.dart';

/// The interceptors one SDK instance added to a [Dio], and the means to take
/// them off again.
///
/// A host-owned Dio also carries the host's own interceptors, so every change
/// made here has to be reversible.
class InterceptorInstaller {
  InterceptorInstaller._(this._dio, this._interceptors);

  final Dio _dio;
  final List<Interceptor> _interceptors;

  /// Adds [interceptors] to [dio] and returns the handle that removes them.
  ///
  /// SDK interceptors left on [dio] for the same [origin] are dropped first,
  /// so initialising twice against one Dio never stacks a second set on top
  /// of a leaked one. Sets installed for other origins are left alone because
  /// another SDK instance may still own them.
  static InterceptorInstaller attach(
    Dio dio,
    List<Interceptor> interceptors, {
    required String? origin,
    required SdkLogger logger,
  }) {
    final stale = dio.interceptors
        .where(
          (existing) => existing is SdkInterceptor && existing.origin == origin,
        )
        .toList(growable: false);
    for (final sdk in stale) {
      dio.interceptors.remove(sdk);
    }
    if (stale.isNotEmpty) {
      logger.warning(
        'replaced ${stale.length} SDK interceptor(s) left on the Dio; '
        'was dispose() called on the previous instance?',
      );
    }
    dio.interceptors.addAll(interceptors);
    return InterceptorInstaller._(dio, List<Interceptor>.of(interceptors));
  }

  /// Removes the interceptors this handle added and nothing else.
  void detach() {
    for (final interceptor in _interceptors) {
      _dio.interceptors.remove(interceptor);
    }
  }
}
