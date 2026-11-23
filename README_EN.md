# flslte_sdk

**English** | [简体中文](README.md)

A Flutter SDK for **XBoard** and **V2Board** subscription panels. It covers the
account domain: authentication, user profile, subscription state, plans, orders,
payments, coupons, invitations, announcements, support tickets and the knowledge
base.

The primary host is [FlClash](https://github.com/chen08209/FlClash). The package
reuses its toolchain constraints and imports nothing the host does not already
ship.

```yaml
environment:
  sdk: '>=3.10.0 <4.0.0'
  flutter: '>=3.50.0'
```

## Table of contents

- [Installation](#installation)
- [Quick start](#quick-start)
- [Initialisation parameters](#initialisation-parameters)
- [Remote address](#remote-address)
- [Authentication model](#authentication-model)
- [Modules](#modules)
- [Panel capabilities](#panel-capabilities)
- [Units and formatting](#units-and-formatting)
- [Error handling](#error-handling)
- [Transport and proxy](#transport-and-proxy)
- [Order and payment flow](#order-and-payment-flow)
- [Diagnostics](#diagnostics)
- [Architecture](#architecture)
- [Testing](#testing)
- [Known limitations](#known-limitations)
- [Documentation](#documentation)

---

## Installation

```yaml
dependencies:
  flslte_sdk:
    path: ../flslte_sdk
```

The package performs no code generation. Every model is a hand-written immutable
class, so a vendored copy compiles without `build_runner`.

---

## Quick start

```dart
import 'package:flslte_sdk/flslte_sdk.dart';

final sdk = await FlslteSDK.initialize(
  baseUrl: 'https://panel.example.com',
  panelType: 'xboard',
);

final config = await sdk.appConfig.getPublicConfig();
if (config.requiresEmailCode) {
  // render the verification-code field
}

final result = await sdk.login(email: email, password: password);
final subscription = await sdk.subscription.getSubscription();
print(subscription.subscribeUrl);

await sdk.dispose();
```

`initialize` throws `ConfigException` for an empty base URL, an unsupported
panel type or a plaintext base URL without opting in. `dispose` releases the
transport and closes the authentication stream; register it with the host's
lifecycle, for example `ref.onDispose(sdk.dispose)`.

---

## Initialisation parameters

```dart
static Future<FlslteSDK> initialize({
  required String baseUrl,
  required String panelType,
  HttpConfig httpConfig = const HttpConfig(),
  LogConfig logConfig = const LogConfig(),
  SdkErrorMessages? messages,
  TokenStorageMode storageMode = TokenStorageMode.persistent,
  String? language,
  TokenStore? tokenStore,
})
```

| Parameter | Meaning |
|---|---|
| `baseUrl` | Panel site root; see [Remote address](#remote-address) |
| `panelType` | `xboard` or `v2board`, case insensitive |
| `httpConfig` | Timeouts, user agent, proxy, host transport |
| `logConfig` | Diagnostic verbosity; silent by default |
| `messages` | Overrides the built-in error texts |
| `storageMode` | `persistent` or `memory` |
| `language` | `Content-Language` value and the built-in text set |
| `tokenStore` | Host-supplied token persistence |

`language` accepts `zh-CN`, `zh-TW`, `en-US`, `ja-JP`, `vi-VN`, `ko-KR` and
`fa-IR`. It selects the built-in message set unless `messages` is passed: a
`zh` tag uses Chinese, every other tag uses English.

---

## Remote address

`baseUrl` is the **panel site root**, not the API prefix:

```dart
baseUrl: 'https://panel.example.com'   // correct
baseUrl: 'https://panel.example.com/api/v1'   // wrong: the SDK adds /api/v1 itself
```

The value is normalised by removing one trailing slash. A plaintext `http://`
URL is rejected unless `allowInsecureBaseUrl` is enabled, because every request
carries an access token:

```dart
final sdk = await FlslteSDK.initialize(
  baseUrl: 'http://192.168.1.10:8080',
  panelType: 'v2board',
  httpConfig: const HttpConfig.development(),
);
```

`HttpConfig.development()` is the only preset that permits cleartext transport.

---

## Authentication model

Login answers two tokens, and they are not interchangeable:

| Field | Meaning | Use |
|---|---|---|
| `auth_data` | API access token | attached to every authenticated request |
| `token` | subscription secret (32 hex characters) | appended to the subscription URL only |

`FlslteSDK.login` and `register` store `auth_data` automatically. A token
obtained out of band, for example after a panel-side quick login, is adopted
with `adoptAccessToken`.

The authorization header shape is fixed per panel and is never inferred from the
token content:

| Panel | Header |
|---|---|
| `xboard` | `Authorization: Bearer <auth_data>` |
| `v2board` | `Authorization: <auth_data>` |

Session state is exposed as a stream:

```dart
sdk.authStateStream.listen((state) {
  if (state == AuthState.unauthenticated) {
    // route to the login screen
  }
});
```

A `401` or `403` raises `AuthException` and leaves the stored token in place;
the logout policy belongs to the host. Logout is local only, as neither panel
exposes a logout endpoint.

---

## Modules

Each module is reachable as a getter on the SDK instance.

| Getter | Coverage |
|---|---|
| `sdk.auth` | login, register, email code, password reset, one-time login URL |
| `sdk.user` | profile, dashboard counters, preferences, password, sessions, commission transfer |
| `sdk.subscription` | current plan and quotas, subscription URL, traffic log, renewal |
| `sdk.plan` | plan catalogue |
| `sdk.order` | orders, checkout, payment methods, coupons |
| `sdk.ticket` | support tickets, withdrawal requests |
| `sdk.coupon` | standalone coupon validation |
| `sdk.invite` | invite codes, commission records, invite link |
| `sdk.notice` | announcements |
| `sdk.knowledge` | knowledge base |
| `sdk.appConfig` | public site config and authenticated runtime config |

The complete signature list is in
[`docs/INTEGRATION_GUIDE.md`](docs/INTEGRATION_GUIDE.md).

---

## Panel capabilities

Capabilities are declared rather than inferred, so a host can hide unsupported
UI before a call fails:

```dart
final caps = sdk.capabilities;
if (caps.supportsDeposit) {
  await sdk.order.createDepositOrder(amountCents: 1000);
}
```

| Capability | xboard | v2board |
|---|---|---|
| `supportsDeposit` | ✗ | ✓ |
| `supportsAutoRenewal` | ✗ | ✓ |
| `supportsTelegramUnbind` | ✗ | ✓ |
| `supportsNewPeriod` | ✗ | ✓ |
| `exposesOnlineDevices` | ✗ | ✓ |
| `exposesSessionList` | ✓ | ✓ |
| `noticePageSize` | `5` (fixed) | caller chosen |

An unsupported method raises `UnsupportedOperationException` without sending a
request. Plan renewal additionally requires the panel to allow it:

```dart
final subscription = await sdk.subscription.getSubscription();
if (sdk.capabilities.supportsNewPeriod && subscription.allowNewPeriod) {
  await sdk.subscription.requestNewPeriod();
}
```

---

## Units and formatting

| Kind | Unit | Field naming |
|---|---|---|
| Money | integer **cents** | `*Cents` |
| User traffic | integer **bytes** | `transferEnable`, `uploadBytes`, … |
| Plan quota | **gigabytes** | `*Gb` |
| Expiry | `DateTime?`, `null` means never | `expiredAt` |

The panels serialise plan prices differently. The SDK normalises both into
cents, so callers never branch on the panel:

| Panel | Wire format | Handled by |
|---|---|---|
| `xboard` | integer cents (`1800`) | `PriceFormat.cents` |
| `v2board` | integer cents (`1990`) | `PriceFormat.cents` |

A raw `Plan` model reached through `getSubscribe` carries a `prices` map in
decimal currency; the decoder detects that shape and scales it.

Display helpers:

```dart
MoneyUnit.toDisplay(1990);                       // 19.9
TrafficFormatter.humanize(1073741824);           // '1.00 GB'
TrafficFormatter.usageRatio(total: t, used: u);  // 0.0 – 1.0
```

---

## Error handling

Every failure raised by the SDK is a `FlslteException`:

```
FlslteException
├── ConfigException
├── NetworkException
├── RequestTimeoutException
├── RequestCancelledException
├── CertificateException
├── AuthException
├── ApiException
├── EnvelopeException
└── UnsupportedOperationException
```

```dart
try {
  await sdk.order.createOrder(planId: 2, period: OrderPeriod.yearly);
} on AuthException {
  // credentials rejected or the token expired
} on ApiException catch (e) {
  showToast(e.message);   // the panel's own localised text
} on FlslteException catch (e) {
  showToast(e.message);
}
```

V2Board reports business failures as HTTP 500, so a reply is classified by the
panel envelope parser rather than by status code. Do not branch on status codes
in host code; branch on the exception type.

Built-in messages cover both Chinese and English. Pass `messages` to override
either set, or to supply a translation:

```dart
final sdk = await FlslteSDK.initialize(
  baseUrl: baseUrl,
  panelType: 'v2board',
  language: 'en-US',
  messages: const SdkErrorMessages.english().copyWith(
    unauthorized: 'Please sign in again',
  ),
);
```

---

## Transport and proxy

The SDK carries no proxy implementation. A host that already owns a proxy stack
injects its transport, which is the recommended integration path:

```dart
final sdk = await FlslteSDK.initialize(
  baseUrl: baseUrl,
  panelType: 'v2board',
  httpConfig: HttpConfig(dio: hostDio),   // or a dedicated Dio owned by the host
);
```

When a host Dio is supplied the SDK leaves its `BaseOptions` untouched and
applies its own timeouts, response type and headers per request. Its
interceptors act only on requests addressed to the panel origin, so the host's
own traffic on the same instance is unaffected. The instance is not closed on
`dispose`.

A host that prefers to keep its transport separate can instead implement
`ProxyAdapter` and pass `proxyUrl`:

```dart
class ClashProxyAdapter implements ProxyAdapter {
  @override
  void attach(Dio dio, ProxyEndpoint endpoint) {
    // route dio through the host's own client
  }
}

final sdk = await FlslteSDK.initialize(
  baseUrl: baseUrl,
  panelType: 'xboard',
  httpConfig: const HttpConfig(proxyUrl: 'socks5://127.0.0.1:7890'),
);
```

`proxyUrl` is parsed into a `ProxyEndpoint` carrying host, port and optional
credentials. Without an adapter the request goes direct.

---

## Order and payment flow

```dart
final tradeNo = await sdk.order.createOrder(
  planId: 2,
  period: OrderPeriod.monthly,
  couponCode: 'SAVE20',
);

final methods = await sdk.order.getPaymentMethods();
final checkout = await sdk.order.checkout(
  tradeNo: tradeNo,
  paymentMethodId: methods.first.id,
);

switch (checkout.type) {
  case CheckoutType.qrCode:
    renderQr(checkout.target!);
  case CheckoutType.redirect:
    launchUrl(checkout.target!);
  case CheckoutType.free:
  case CheckoutType.synchronousPaid:
    await refreshSubscription();
}

while (true) {
  final status = await sdk.order.checkStatus(tradeNo);
  if (OrderStatus.terminal.contains(status)) break;
  await Future<void>.delayed(const Duration(seconds: 3));
}
```

`checkout` answers outside the standard envelope; the SDK maps its `type` field
to `CheckoutResult`:

| `type` | Meaning |
|---|---|
| `-1` | free, already activated |
| `0` | QR payload |
| `1` | redirect URL |
| `2` | paid in-band |

`checkPaymentStatus` is the classified form of `checkStatus`, intended for
polling loops: stop when `result.isSettled` is true.

---

## Diagnostics

```dart
final sdk = await FlslteSDK.initialize(
  baseUrl: baseUrl,
  panelType: 'xboard',
  logConfig: const LogConfig(level: SdkLogLevel.debug),
);
```

Logs record the request method, the endpoint path, the status code and the
payload shape. Query strings are dropped and bodies are never logged, so a
subscription token carried in a URL query cannot reach a log sink.

---

## Architecture

```
lib/
├── flslte_sdk.dart              public export surface
└── src/
    ├── sdk/                     FlslteSDK facade, resource wiring
    ├── core/
    │   ├── config/              SdkConfig, HttpConfig, LogConfig, constants
    │   ├── http/                HttpClient, transport, interceptors
    │   ├── auth/                token manager, token store, header style
    │   ├── response/            ApiEnvelope, EnvelopeParser
    │   ├── error/               exception hierarchy, mapper
    │   ├── logging/
    │   └── utils/               JSON readers, price and traffic codecs
    ├── contracts/               one interface per capability
    ├── models/                  shared immutable models
    └── panels/
        ├── panel_type.dart      xboard | v2board
        ├── panel_profile.dart   per-panel strategy value object
        ├── panel_registry.dart  the only place aware of both panels
        ├── api_paths.dart       endpoint interface
        ├── xboard/              paths, envelope parser, api implementations
        └── v2board/             paths, envelope parser, api implementations
```

Dependencies point one way: `sdk → panels → contracts → models`, with
`panels → core`. The two panels never import each other; `PanelRegistry` is the
single meeting point. Adding a panel means adding one `panels/<name>/`
directory and one `switch` arm in the registry.

---

## Testing

```bash
flutter pub get
flutter analyze   # no issues
flutter test      # 187 tests
```

Tests run offline through a `dio` `HttpClientAdapter` stand-in
(`test/support/mock_adapter.dart`); no panel account is required.

Architecture is enforced by tests rather than described in prose:

- `test/arch/layering_test.dart` pins the dependency direction and panel
  isolation.
- `test/arch/no_hardcoded_fields_test.dart` rejects inline wire field names,
  numeric status codes and literal endpoint paths.
- `test/panels/endpoint_contract_test.dart` checks every path the SDK calls
  against `test/panels/panel_routes.json`, generated from the panel route files
  by `tool/sync_routes.dart`.

CI runs formatting, analysis and the full suite on every push and pull request.

---

## Known limitations

- **Token storage defaults to plaintext.** `TokenStorageMode.persistent` writes
  through `shared_preferences`. `sdk.tokenSecurity` reports `plaintext` so a
  host can warn the user; a production host should inject a keystore-backed
  `TokenStore`.
- **No certificate pinning.** Transport security is the platform's TLS.
- **No automatic retry and no request deduplication.** Idempotency cannot be
  assumed in general, so the caller decides.
- **A `401` does not sign the user out.** The SDK raises `AuthException` and
  leaves the token in place; the logout policy belongs to the host.
- **Panel endpoints not wrapped:** `checkLogin` (covered by `getInfo`),
  `telegram/getBotInfo` (V2Board only), `redeemgiftcard`, `gift-card/*` and
  `server/fetch`.
- **CI exercises a mocked transport.** No live panel account is used.

---

## Documentation

The Chinese README is the primary one; this file mirrors it.

| Document | Content |
|---|---|
| [`README.md`](README.md) | 简体中文 README (primary) |
| [`docs/INTEGRATION_GUIDE.md`](docs/INTEGRATION_GUIDE.md) | Full host integration: installation, parameters, tokens, all modules, model fields, errors |
| [`docs/FLCLASH_INTEGRATION.md`](docs/FLCLASH_INTEGRATION.md) | FlClash-specific wiring: host transport, Riverpod, login-to-import flow |
| [`docs/STANDARDS.md`](docs/STANDARDS.md) | Engineering rules: dependency direction, naming, size limits, forbidden patterns |
| [`docs/README.md`](docs/README.md) | Reading order by role |
