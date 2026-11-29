import 'package:dio/dio.dart';

import '../config/constants/http_constants.dart';
import '../config/http_config.dart';
import '../logging/sdk_logger.dart';
import '../utils/proxy_endpoint.dart';
import 'proxy_adapter.dart';

/// The transport the SDK sends through, plus the per-request overrides it needs.
///
/// Splitting the two keeps the SDK's settings off the host: when a host Dio is
/// adopted, its [BaseOptions] are left untouched and every SDK-specific value
/// travels on the individual request instead.
class DioTransport {
  const DioTransport({
    required this.dio,
    required this.requestOptions,
    required this.ownsDio,
  });

  final Dio dio;

  /// Applied to every request the SDK sends. [Options.headers] may hold `null`
  /// for a header name, which the HTTP layer reads as "delete the host's value".
  final Options requestOptions;

  /// `false` when the host supplied [dio] and therefore owns its lifecycle.
  final bool ownsDio;
}

/// Builds or adopts the [Dio] instance used by the SDK.
///
/// Two modes:
/// - **Own transport** — the SDK creates a Dio and, when `proxyUrl` is set,
///   asks the injected [ProxyAdapter] to route it.
/// - **Host transport** — `HttpConfig.dio` is supplied, so the host already
///   owns the adapter and proxy stack. The SDK reuses that instance without
///   modifying it, because the same instance usually serves the host's own
///   requests.
class DioFactory {
  const DioFactory({
    required this.baseUrl,
    required this.httpConfig,
    required this.logger,
    this.proxyAdapter = const NoopProxyAdapter(),
  });

  final String baseUrl;
  final HttpConfig httpConfig;
  final SdkLogger logger;
  final ProxyAdapter proxyAdapter;

  /// Returns the transport the SDK will use.
  ///
  /// Response bodies are decoded by the envelope parser, so the transport keeps
  /// raw text and never performs its own JSON decode.
  DioTransport create() {
    final hostDio = httpConfig.dio;
    if (hostDio != null) {
      return _adopt(hostDio);
    }
    return _build();
  }

  /// Reuses the host instance without touching its configuration.
  ///
  /// The SDK's `baseUrl` is never written into the host's `BaseOptions`; the
  /// HTTP layer resolves the panel path against it and sends absolute URLs.
  /// Everything else the SDK depends on travels on the request: the timeouts
  /// and `ResponseType.plain`. The host's `Authorization` header is suppressed
  /// per request on panel traffic only, so a leftover host credential cannot
  /// leak to the panel; the SDK's own interceptor supplies the panel token
  /// instead, and requests to other origins pass through untouched.
  DioTransport _adopt(Dio hostDio) {
    logger.info('reusing host Dio for $baseUrl');
    return DioTransport(
      dio: hostDio,
      requestOptions: Options(
        responseType: ResponseType.plain,
        contentType: HttpConstants.mimeJson,
        connectTimeout: httpConfig.connectTimeout,
        receiveTimeout: httpConfig.receiveTimeout,
        sendTimeout: httpConfig.sendTimeout,
      ),
      ownsDio: false,
    );
  }

  DioTransport _build() {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: httpConfig.connectTimeout,
        receiveTimeout: httpConfig.receiveTimeout,
        sendTimeout: httpConfig.sendTimeout,
        responseType: ResponseType.plain,
        contentType: HttpConstants.mimeJson,
        headers: <String, dynamic>{
          HttpConstants.headerAccept: HttpConstants.mimeJson,
          HttpConstants.headerUserAgent: httpConfig.effectiveUserAgent,
        },
      ),
    );
    if (httpConfig.usesProxy) {
      _attachProxy(dio);
    }
    return DioTransport(
      dio: dio,
      requestOptions: Options(
        responseType: ResponseType.plain,
        contentType: HttpConstants.mimeJson,
      ),
      ownsDio: true,
    );
  }

  void _attachProxy(Dio dio) {
    final endpoint = ProxyEndpoint.parse(httpConfig.proxyUrl);
    if (endpoint == null) {
      logger.warning('proxy url could not be parsed, using direct connection');
      return;
    }
    proxyAdapter.attach(dio, endpoint);
    logger.info('proxy attached: ${endpoint.host}:${endpoint.port}');
  }
}
