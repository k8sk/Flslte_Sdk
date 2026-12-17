# Remote endpoint configuration

SDK startup uses the built-in fallback or a verified cached snapshot, then
refreshes mirrors in the background. `RemoteConfigSource` chooses the highest
valid signed generation and activates the APIs in `panels.json`. A mirror can
be a directory URL or a full `index.json` URL. Mirrors must agree on each
generation.

```dart
final configSource = RemoteConfigSource(
  bootstrap: BootstrapConfig(
    mirrors: const [
      'https://config-a.example/sdk/index.json',
      'https://config-b.example/sdk/',
    ],
    publicKeys: const {
      'production-2026': 'BASE64_ED25519_PUBLIC_KEY',
    },
    fetchTimeout: HttpConstants.configFetchTimeout,
  ),
  fallbackClusterId: 'production',
  panelType: 'xboard',
  fallbackEndpoints: const [
    ApiEndpoint(
      id: 'fallback-primary',
      clusterId: 'production',
      baseUrl: 'https://panel.example',
      priority: 1,
      panelType: 'xboard',
    ),
  ],
  store: PrefsSnapshotStore(),
  logger: SdkLogger(const LogConfig()),
  probe: probeReadOnlyPanelRoute,
  fetch: fetchConfigBytes,
);

final sdk = await FlslteSDK.initialize(
  baseUrl: 'https://panel.example',
  panelType: 'xboard',
  remoteConfigSource: configSource,
  tokenStore: secureTokenStore,
);

final refreshState = await sdk.refreshRemoteConfig();
await sdk.dispose();
```

`fetchConfigBytes` is the host's network adapter. It must return the response
body as bytes and throw on non-success responses. Use the host's configured
proxy and TLS policy when fetching manifests and files. The public key is a
bootstrap trust anchor and must be provisioned with the application; the
private signing key stays on the publishing system.

Each mirror serves an `index.json` manifest and the files named by it. The
manifest is Ed25519 signed and carries SHA-256 hashes, schema version,
generation, and file versions. `panels.json` must be marked required and names
the cluster, panel type, health-check policy, and API endpoints:

```json
{
  "cluster_id": "production",
  "panel_type": "xboard",
  "health_check": {
    "enabled": true,
    "interval_seconds": 60,
    "timeout_ms": 4000,
    "failure_threshold": 2,
    "recovery_threshold": 2
  },
  "endpoints": [
    { "id": "primary", "base_url": "https://panel-a.example", "priority": 1 },
    { "id": "backup", "base_url": "https://panel-b.example", "priority": 2 }
  ]
}
```

The required `HealthProbe` must call a panel-specific read-only health route
and return its verdict. Request failures also drive endpoint failover.
Cached manifests and file hashes are reverified before cached endpoints can
receive the panel token. Updates replace the resolver in place, and the
interceptor origin allowlist follows only the verified active snapshot.
