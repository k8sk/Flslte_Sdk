# flslte_sdk

**English** | [简体中文](README.md)

A Flutter SDK for **XBoard** and **V2Board** subscription panels. It wraps the
inconsistent HTTP interfaces of both panels behind one typed Dart API covering
the account domain: authentication, user profile, subscription state, plans,
orders, payments, coupons, invitations, announcements, support tickets and the
knowledge base.

The primary host is [FlClash](https://github.com/chen08209/FlClash). The package
depends only on `dio` and `shared_preferences`, matching the host toolchain; it
uses no code generation and all models are hand written.

---

## Highlights

- **One protocol** — header style, response envelope and price units differ per
  panel; the SDK absorbs the differences so business code never branches
- **Declared capabilities** — `sdk.capabilities` states what each panel
  supports; unsupported methods raise `UnsupportedOperationException` without
  sending a request
- **Uniform errors** — every failure is a `FlslteException` subclass carrying a
  displayable message and the HTTP status code
- **Injectable transport** — reuse the host Dio through its existing proxy
  stack; interceptors act only on panel traffic and are removed on `dispose`
- **Token security contract** — `TokenStore` / `TokenSecurity` tiers let a
  production host inject a platform keystore implementation

## Installation

```yaml
dependencies:
  flslte_sdk:
    path: ../flslte_sdk
```

Requires Dart ≥ 3.10 and Flutter ≥ 3.50 (aligned with the FlClash main branch).

## Quick start

```dart
import 'package:flslte_sdk/flslte_sdk.dart';

final sdk = await FlslteSDK.initialize(
  baseUrl: 'https://panel.example.com',   // panel root, without /api
  panelType: 'xboard',                    // or 'v2board'
  // production hosts must inject a keystore-backed TokenStore
  // (see the integration guide, section 6)
);

await sdk.appConfig.getPublicConfig();    // public config for the login form
await sdk.login(email: email, password: password);
final subscription = await sdk.subscription.getSubscription();
print(subscription.subscribeUrl);

await sdk.dispose();
```

## Key conventions

| Kind | Convention |
|---|---|
| Money | integer **cents** (field names end in `Cents`) |
| Traffic | integer **bytes**; plan quota in **GB** |
| Tokens | `auth_data` authenticates the API; `token` is the subscription secret, never an API credential |
| 401 / 403 | raises `AuthException`; the token stays by default, `AuthFailurePolicy.clearToken` clears it and broadcasts the unauthenticated state |
| Token storage | plaintext by default (the SDK logs a warning); production hosts **must** inject a `TokenStore` |

## Quality

- 363 offline tests running against a mocked transport, no panel account needed
- Layering direction, panel isolation, endpoint contracts and the no-hardcoding
  rule are enforced mechanically by architecture tests
- CI runs formatting, static analysis and the full suite on every push and PR

## Known limitations

- No certificate pinning; transport security is the platform's TLS
- Automatic retry is limited to `safe` endpoints; orders, payments and
  withdrawals are never replayed
- Panel endpoints not wrapped: `checkLogin`, `telegram/getBotInfo`,
  `redeemgiftcard`, `gift-card/*`, `server/fetch`
- Token storage defaults to plaintext; commercial clients must inject a
  keystore-backed `TokenStore`
- Installer signature checks (APK certificate / Authenticode) must be supplied
  as a host `PackageVerifier`; without one every install is refused

---

## Documentation

| Document | Content |
|---|---|
| [`docs/INTEGRATION_GUIDE.md`](docs/INTEGRATION_GUIDE.md) | Full integration guide: installation, parameters, tokens, all modules, model fields, errors |
| [`docs/FLCLASH_INTEGRATION.md`](docs/FLCLASH_INTEGRATION.md) | FlClash-specific wiring: host transport, Riverpod, login-to-import flow |
| [`docs/STANDARDS.md`](docs/STANDARDS.md) | Engineering rules: dependency direction, naming, size limits, forbidden patterns |
| [`docs/README.md`](docs/README.md) | Reading order by role |

---

## License

[MIT](LICENSE) © 2026 shgnx7
