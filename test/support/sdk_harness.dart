import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';

import 'mock_adapter.dart';

/// Builds an SDK instance whose transport answers from [adapter].
///
/// The token store is memory-only and logging is off, so a test never touches
/// preferences and never writes diagnostics.
Future<FlslteSDK> createTestSdk({
  required MockAdapter adapter,
  String baseUrl = 'https://panel.test',
  String panelType = 'xboard',
  TokenStore? tokenStore,
  SdkErrorMessages messages = const SdkErrorMessages(),
  String? language,
  AuthFailurePolicy authFailurePolicy = AuthFailurePolicy.keepToken,
  ApiEndpointResolver? endpointResolver,
}) async {
  final dio = Dio()
    ..httpClientAdapter = adapter
    ..options = BaseOptions(baseUrl: baseUrl);
  return FlslteSDK.initialize(
    baseUrl: baseUrl,
    panelType: panelType,
    httpConfig: HttpConfig(dio: dio),
    messages: messages,
    language: language,
    tokenStore: tokenStore ?? MemoryTokenStore(),
    storageMode: TokenStorageMode.memory,
    authFailurePolicy: authFailurePolicy,
    endpointResolver: endpointResolver,
  );
}

/// Seeds the access token without going through a login round trip.
Future<FlslteSDK> createAuthedTestSdk({
  required MockAdapter adapter,
  String panelType = 'xboard',
  String token = 'test-access-token',
  AuthFailurePolicy authFailurePolicy = AuthFailurePolicy.keepToken,
}) async {
  final sdk = await createTestSdk(
    adapter: adapter,
    panelType: panelType,
    authFailurePolicy: authFailurePolicy,
  );
  await sdk.adoptAccessToken(token);
  return sdk;
}
