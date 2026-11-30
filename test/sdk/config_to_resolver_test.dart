import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/config_fixture.dart';
import '../support/mock_adapter.dart';

/// Serves every request with the same panel envelope and records each call.
class _HostRecorder implements HttpClientAdapter {
  _HostRecorder(this.reply);

  final MockReply reply;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      reply.body,
      reply.statusCode,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'signed panels.json drives the resolver the SDK actually uses',
    () async {
      // 1. Publish a signed config containing panels.json.
      final signer = await SigningFixture.create();
      final panelsJson = jsonEncode(<String, dynamic>{
        'cluster_id': 'prod',
        'panel_type': 'xiaoV2Board',
        'endpoints': <dynamic>[
          <String, dynamic>{
            'id': 'api-backup',
            'base_url': 'https://backup.test',
            'priority': 2,
          },
          <String, dynamic>{
            'id': 'api-primary',
            'base_url': 'https://primary.test',
            'priority': 1,
          },
        ],
      });
      final files = <String, List<int>>{'panels.json': utf8Bytes(panelsJson)};
      final urls = <String, List<int>>{
        'https://cfg.test/panels.json': files['panels.json']!,
      };
      urls['https://cfg.test/index.json'] = utf8Bytes(
        await signer.signManifest(manifestBody(generation: 3, files: files)),
      );

      final fetch = mapFetcher(urls);
      final manager = RemoteConfigManager(
        mirrors: <ConfigMirror>[
          ConfigMirror(id: 'mirror-0', rootUrl: 'https://cfg.test'),
        ],
        validator: ConfigValidator(
          verifier: ConfigSignatureVerifier(signer.trustStore),
          fetch: fetch,
          logger: SdkLogger(const LogConfig()),
        ),
        store: MemorySnapshotStore(),
        logger: SdkLogger(const LogConfig()),
        fetch: fetch,
      );

      // 2. Fetch and commit it.
      final refresh = await manager.refresh();
      expect(refresh.outcome, RefreshOutcome.committed);

      // 3. Turn the committed panels.json into a resolver.
      final panels = PanelsConfig.tryFromJson(
        jsonDecode(manager.readText('panels.json')!),
      )!;
      expect(panels.isUsable, isTrue);

      final resolver = PanelResolverFactory.create(
        config: panels,
        probe: PanelResolverFactory.alwaysHealthy,
        logger: SdkLogger(const LogConfig()),
      )!;

      // 4. Boot the SDK with that resolver and make a real panel call.
      final adapter = _HostRecorder(
        MockReply.json(<String, dynamic>{
          'status': 'success',
          'data': <String, dynamic>{'email': 'a@b.c'},
        }),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final sdk = await FlslteSDK.initialize(
        baseUrl: 'https://ignored.test',
        panelType: panels.panelType!,
        httpConfig: HttpConfig(dio: dio),
        tokenStore: MemoryTokenStore(),
        endpointResolver: resolver,
      );
      await sdk.adoptAccessToken('jwt');
      final info = await sdk.user.getInfo();

      // The call went to the highest-priority configured endpoint, not baseUrl.
      expect(info.email, 'a@b.c');
      expect(adapter.requests.single.uri.host, 'primary.test');
      // And it spoke the V2Board contract (raw JWT) the panels.json named.
      expect(
        adapter.requests.single.headers[HttpConstants.headerAuthorization],
        'jwt',
      );

      await sdk.dispose();
    },
  );

  test('an unsigned config never reaches the resolver', () async {
    final signer = await SigningFixture.create();
    final stranger = await SigningFixture.create();
    final files = <String, List<int>>{
      'panels.json': utf8Bytes('{"cluster_id":"prod","endpoints":[]}'),
    };
    final urls = <String, List<int>>{
      'https://cfg.test/panels.json': files['panels.json']!,
      // Signed by a key nobody trusts.
      'https://cfg.test/index.json': utf8Bytes(
        await stranger.signManifest(manifestBody(generation: 1, files: files)),
      ),
    };
    final fetch = mapFetcher(urls);
    final manager = RemoteConfigManager(
      mirrors: <ConfigMirror>[
        ConfigMirror(id: 'mirror-0', rootUrl: 'https://cfg.test'),
      ],
      validator: ConfigValidator(
        verifier: ConfigSignatureVerifier(signer.trustStore),
        fetch: fetch,
        logger: SdkLogger(const LogConfig()),
      ),
      store: MemorySnapshotStore(),
      logger: SdkLogger(const LogConfig()),
      fetch: fetch,
    );

    final refresh = await manager.refresh();

    expect(refresh.outcome, RefreshOutcome.unavailable);
    expect(manager.readText('panels.json'), isNull);
  });
}
