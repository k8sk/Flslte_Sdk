# FlClash 集成指南

> 目标：在 FlClash 二开中实现「用户登录面板 → 自动发现订阅 → 一键导入」的商业闭环，
> 用户无需粘贴订阅链接。
>
> 前提：FlClash 已有自己的订阅下载与代理链路，本 SDK **只负责账号域**，不接管订阅传输。

---

## 1. 职责边界

| 能力 | 归属 | 说明 |
|---|---|---|
| 登录 / 注册 / 找回密码 | **SDK** | `sdk.auth.*` |
| 取订阅 URL | **SDK** | `sdk.subscription.getSubscribeUrl()` |
| 套餐 / 订单 / 支付 | **SDK** | `sdk.plan.*`、`sdk.order.*` |
| 工单 / 公告 / 邀请 | **SDK** | `sdk.ticket.*` 等 |
| 订阅内容下载 | **FlClash** | `request.getFileResponseForUrl` |
| `subscription-userinfo` 解析 | **FlClash** | `SubscriptionInfo.formHString` |
| 代理链路 / UA / 超时 | **FlClash** | `Request._clashDio` |
| 内核 / 配置文件落地 | **FlClash** | `Profile.saveFile` |

**关键约束**：SDK 的请求必须走 FlClash 的代理链路。否则用户在「仅代理出网」环境下登录会失败。

---

## 2. 传输层接入（必做）

FlClash 的 `lib/common/request.dart` 已有三套 Dio：

| 实例 | 用途 | 是否走代理 |
|---|---|---|
| `request.dio` | GitHub API、更新检查 | ❌ 直连 |
| `request._clashDio` | 订阅下载 | ✅ 走用户当前节点 |
| `request.releaseDio` | 安装包下载 | ✅ 走代理 + 校验证书 |

SDK 应复用 `_clashDio` 的代理策略。两种做法，**推荐方案 A**。

### 方案 A（推荐）：注入宿主 Dio

SDK 支持 `HttpConfig.dio`，传入后 SDK 不再自建实例、不再接管代理：

```dart
final sdk = await FlslteSDK.initialize(
  baseUrl: 'https://panel.example.com',
  panelType: 'v2board',
  httpConfig: HttpConfig(dio: request.dio),   // 或自建一个走代理的 Dio
);
```

SDK 不修改宿主 Dio 的 `BaseOptions`（宿主 `baseUrl` 原样保留，SDK 用自己的地址拼
绝对 URL），按请求覆盖这几项，其余保持宿主设置：

- `connectTimeout` / `receiveTimeout` / `sendTimeout`
- `responseType: ResponseType.plain`（SDK 自己解析信封）
- `contentType: application/json`、`Accept: application/json`

拦截器行为：

- 只对**面板域名下**的请求注入令牌；面板请求上残留的宿主 `Authorization` 会被替换
- 宿主发往其他域名的请求**原样通过**（含 `Authorization` 头），不会被 SDK 改写
- SDK 安装的拦截器在 `sdk.dispose()` 时**精确移除**；同一 Dio 上重复 `initialize`
  也不会叠加
- 宿主 Dio 在 `sdk.dispose()` 时**不会被关闭**（`HttpClient.ownsDio == false`）

### 方案 B：实现 ProxyAdapter

如果不想复用宿主 Dio，让 SDK 自建实例但接入代理：

```dart
class ClashProxyAdapter implements ProxyAdapter {
  const ClashProxyAdapter(this.port);

  final int port;

  @override
  void attach(Dio dio, ProxyEndpoint endpoint) {
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        client.findProxy = (uri) => 'PROXY ${endpoint.host}:${endpoint.port}';
        return client;
      },
    );
  }
}
```

> 但 FlClash 的代理是按「当前选中节点」动态变化的，端口并不固定，
> 所以方案 B 只适合你已经有固定本地混合端口（如 `7890`）的场景。

### 最贴合 FlClash 的做法

在 `lib/common/request.dart` 里为 SDK 新增一个专用实例，复用 `_findProxy`：

```dart
// request.dart 内新增，不改动现有字段
late final Dio panelDio;

// 构造函数内
panelDio = Dio();
panelDio.httpClientAdapter = IOHttpClientAdapter(
  createHttpClient: () {
    final client = HttpClient();
    client.findProxy = _findProxy;   // 复用现有代理解析
    client.userAgent = globalState.ua;
    return client;
  },
);
```

然后 `HttpConfig(dio: request.panelDio)`。

**为什么不用 `_clashDio` 本身**：它被 `_download` 用于订阅内容，`baseUrl` 和 `responseType` 被 SDK 覆盖后会互相干扰。独立实例最干净。

---

## 3. Riverpod 包装

FlClash 用 `riverpod_annotation`（见 `lib/providers/core.dart`）。SDK 是纯 Dart 对象，用普通 `Provider` 持有即可。

```dart
// lib/providers/panel.dart
import 'package:fl_clash/common/request.dart';
import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'panel.g.dart';

/// 面板连接配置，登录页写入。
class PanelTarget {
  const PanelTarget({required this.baseUrl, required this.panelType});

  final String baseUrl;
  final String panelType;   // 'xboard' | 'v2board'
}

@riverpod
class PanelTargetNotifier extends _$PanelTargetNotifier {
  @override
  PanelTarget? build() => null;

  void set(PanelTarget target) => state = target;
}

/// SDK 实例。baseUrl 变化时自动重建。
@riverpod
Future<FlslteSDK?> panelSdk(Ref ref) async {
  final target = ref.watch(panelTargetNotifierProvider);
  if (target == null) return null;

  final sdk = await FlslteSDK.initialize(
    baseUrl: target.baseUrl,
    panelType: target.panelType,
    httpConfig: HttpConfig(dio: request.panelDio),
  );

  ref.onDispose(sdk.dispose);
  return sdk;
}

/// 登录态，供 UI 监听。
@riverpod
bool isPanelLoggedIn(Ref ref) {
  final sdk = ref.watch(panelSdkProvider).valueOrNull;
  return sdk?.isAuthenticated ?? false;
}
```

---

## 4. 登录 → 订阅 → 导入

### 4.1 登录并自动导入

```dart
Future<void> loginAndImport({
  required WidgetRef ref,
  required String email,
  required String password,
}) async {
  final sdk = await ref.read(panelSdkProvider.future);
  if (sdk == null) {
    throw StateError('panel target not set');
  }

  await sdk.login(email: email, password: password);

  final subscribeUrl = await sdk.subscription.getSubscribeUrl();
  if (subscribeUrl.isEmpty) {
    throw StateError('panel returned an empty subscription url');
  }

  await ref
      .read(profilesActionProvider.notifier)
      .addProfileFromUrl(subscribeUrl);
}
```

### 4.2 复用 FlClash 的导入动作

FlClash 已有「从 URL 新增 profile」的动作，不要另写下载逻辑。
定位方式：`lib/providers/actions/` 下的 profile 动作，方法签名形如：

```dart
Future<void> addProfileFromUrl(String url);
```

如果实际方法名不同，用 IDE 跳转确认，**核心是复用 `Profile.normal(url: ...)` + `profile.update(validate: ...)`**：

```dart
// 等价于 FlClash 现有流程
final profile = Profile.normal(url: subscribeUrl);
```

`Profile.update()` 会：
1. `request.getFileResponseForUrl(url)` 下载
2. 读 `subscription-userinfo` 填充 `SubscriptionInfo`
3. `saveFile` 校验并落盘

**这三步全部由 FlClash 完成，SDK 不参与。**

### 4.3 登出

```dart
Future<void> logout(WidgetRef ref) async {
  final sdk = await ref.read(panelSdkProvider.future);
  await sdk?.logout();   // 仅清本地 token，面板无 logout 端点
}
```

---

## 5. 商业闭环各环节

| 场景 | SDK 调用 | UI 建议 |
|---|---|---|
| 注册 | `sdk.register(...)` | 按 `appConfig.getPublicConfig()` 决定是否显示验证码 / 邀请码字段 |
| 登录 | `sdk.login(...)` | 成功后自动拉订阅并导入 |
| 看套餐 | `sdk.plan.getPlans()` | `plan.pricesByPeriod` 直接给出可用周期与价格 |
| 下单 | `sdk.order.createOrder(planId, period)` | `period` 用 `OrderPeriod.monthly` 等常量 |
| 支付 | `sdk.order.checkout(tradeNo, paymentMethodId:)` | 按 `CheckoutResult.type` 分支：二维码 / 跳转 / 已支付 |
| 轮询 | `sdk.order.checkStatus(tradeNo)` | 用 `OrderStatus.terminal.contains(status)` 判断终态 |
| 支付后刷新 | 重新 `sdk.subscription.getSubscribeUrl()` + `profile.update()` | 新订阅 URL 通常不变，但流量与到期时间会变 |
| 续费 / 升级 | 同上，`createOrder` 的 `type` 由面板判定 | 用 `capabilities.supportsDeposit` 决定是否显示充值入口 |

**充值**：仅 v2board 支持。

```dart
if (sdk.capabilities.supportsDeposit) {
  await sdk.order.createDepositOrder(amountCents: 1000);
}
```

---

## 6. 能力位驱动 UI

不要靠 `panelType` 字符串分支，用 `capabilities`：

```dart
final caps = sdk.capabilities;

// 充值入口
if (caps.supportsDeposit) { ... }

// 自动续费开关
if (caps.supportsAutoRenewal) {
  await sdk.user.updatePreferences(
    const UserPreferences(autoRenewal: true),
  );
}

// 解绑 Telegram
if (caps.supportsTelegramUnbind) { ... }

// 公告分页（xboard 固定 5 条）
final pageSize = caps.noticePageSize ?? 20;
```

---

## 7. 错误处理

```dart
try {
  await sdk.login(email: email, password: password);
} on AuthException catch (e) {
  // 凭据错误或 token 失效
  showToast(e.message);
} on ApiException catch (e) {
  // 面板业务错误，message 已是面板返回的本地化文案
  showToast(e.message);
} on NetworkException {
  showToast('网络不可用，请检查代理连接');
} on FlslteException catch (e) {
  showToast(e.message);
}
```

**注意**：V2Board 把业务错误一律返回 HTTP 500，所以**不要按状态码分类**，只按异常类型。

### AuthException 的推荐处理（FlClash）

默认策略下 `401`/`403` 只抛 `AuthException`、不清令牌。对 FlClash 二开推荐二选一：

```dart
// 方案一：捕获后登出并跳登录页（宿主掌控时机）
on AuthException catch (e) {
  showToast(e.message);
  await sdk.logout();
  ref.read(panelTargetNotifierProvider.notifier).set(null); // 触发回登录页
}

// 方案二：初始化时声明拒绝即失效，SDK 负责清令牌并广播未登录
final sdk = await FlslteSDK.initialize(
  ...
  authFailurePolicy: AuthFailurePolicy.clearToken,
);
sdk.authStateStream.listen((state) {
  if (state == AuthState.unauthenticated) {
    // 跳登录页
  }
});
```

只 toast 不登出会形成死循环：令牌已失效，每次请求都 401。

---

## 8. 存储

| 数据 | 存储位置 | 键 |
|---|---|---|
| 访问令牌 | **生产必须注入 keystore 存储**（见下）；默认会明文写入 `shared_preferences` | `flslte.access_token` |
| 面板地址 / 类型 | FlClash 自己的 preferences | 自行定义 |

登出或清理数据时，除了 `sdk.logout()`，还需清掉面板地址，否则下次启动仍会尝试用旧地址初始化。

FlClash 有 `CommonAction.clearAppData` 之类的清理入口，记得把上述键一并加入。

### 推荐 TokenStore 示例

访问令牌是长期有效的 bearer 凭据，明文落盘在 root 设备和备份提取下可读。
**商业客户端必须注入平台密钥库实现**。若 FlClash 已携带
`flutter_secure_storage`，直接用它实现 `TokenStore`；未携带则**不要**为 SDK 单独引入，
沿用宿主已有的安全存储设施：

```dart
// 伪代码骨架：以 flutter_secure_storage 为例，依赖是否引入由宿主决定
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flslte_sdk/flslte_sdk.dart';

class SecureTokenStore implements TokenStore {
  SecureTokenStore(this._storage);

  final FlutterSecureStorage _storage;
  static const _key = 'flslte.access_token';

  @override
  TokenSecurity get security => TokenSecurity.platformKeystore;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) async {
    await _storage.write(key: _key, value: token);
    // 契约：写失败必须抛异常，调用方不能误以为会话可恢复
  }

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

// 注入
final sdk = await FlslteSDK.initialize(
  baseUrl: baseUrl,
  panelType: panelType,
  httpConfig: HttpConfig(dio: request.panelDio),
  tokenStore: SecureTokenStore(const FlutterSecureStorage()),
);
```

契约要求（`INTEGRATION_GUIDE.md` 6.4）：`write` 失败必须抛 `FlslteException`
子类；`security` 如实报告；令牌永不进日志。可用 `sdk.tokenSecurity` 在 UI 上
向用户展示当前保护等级。

---

## 9. 多地址与远程配置（阶段 1–6 新增能力）

前面几节是「单地址 + 手动选面板」。如果你要的是规格书里的
**多 API 自动故障转移 + 远程签名配置**，按本节接线。

### 9.1 整体链路

```
内置 BootstrapConfig ──► RemoteConfigManager ──► panels.json（已验签）
   (镜像根 + 公钥)            (验签/哈希/防回滚/原子提交)        │
                                                                ▼
                                              PanelResolverFactory.create()
                                                                │
                                                                ▼
                                        FlslteSDK.initialize(endpointResolver: …)
```

关键点：**配置必须先过签名验证，才允许影响请求地址**。未验签的
`panels.json` 拿不到 resolver，也就不可能把令牌指向新域名。

### 9.2 启动时加载远程配置

```dart
const bootstrap = BootstrapConfig(
  // 必须内置：首次启动不能靠远程 JSON 告诉客户端去哪下载 JSON。
  mirrors: <String>[
    'https://cfg-a.example.com/flclash',
    'https://cfg-b.example.com/flclash',
  ],
  // 只放公钥；私钥永远不进入客户端。
  publicKeys: <String, String>{
    'config-key-1': '<base64 32-byte ed25519 public key>',
  },
);

Future<PanelsConfig?> loadPanels(Dio dio) async {
  final fetch = (String url) async => (await dio.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      )).data!;

  final manager = RemoteConfigManager(
    mirrors: <ConfigMirror>[
      for (var i = 0; i < bootstrap.mirrors.length; i++)
        ConfigMirror(id: 'mirror-$i', rootUrl: bootstrap.mirrors[i]),
    ],
    validator: ConfigValidator(
      verifier: ConfigSignatureVerifier(
        ConfigTrustStore(bootstrap.publicKeys),
      ),
      fetch: fetch,
      logger: SdkLogger(logConfig),
      schemaPolicy: ConfigSchemaPolicy(
        maxVersion: bootstrap.maxSchemaVersion,
        graceForExpiry: bootstrap.graceForExpiry,
      ),
    ),
    store: PrefsSnapshotStore(),      // 宿主实现 ConfigSnapshotStore
    logger: SdkLogger(logConfig),
    fetch: fetch,
  );

  await manager.restoreCached();      // 先跑本地快照，避免白屏
  final result = await manager.refresh();
  if (result.outcome != RefreshOutcome.committed &&
      result.outcome != RefreshOutcome.upToDate) {
    // 远程不可用：沿用本地快照；首次启动则用内置安全默认值 + 重试入口。
    if (manager.readText('panels.json') == null) {
      return null;
    }
  }
  final raw = manager.readText('panels.json');
  return raw == null ? null : PanelsConfig.tryFromJson(jsonDecode(raw));
}
```

### 9.3 把配置变成 resolver 并启动 SDK

```dart
final panels = await loadPanels(request.dio);
if (panels == null || !panels.isUsable) {
  // 不静默降级成「随便找个地址」——那会把令牌发往未授权域名。
  return showConfigUnavailable();
}

final resolver = PanelResolverFactory.create(
  config: panels,
  // 真实探测：用面板确实提供的只读接口。不要假设存在 /api/health。
  probe: (endpoint) async {
    final sw = Stopwatch()..start();
    try {
      await request.dio.get<dynamic>(
        '${endpoint.baseUrl}/api/v1/guest/comm/config',
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
      return ProbeResult.healthy(sw.elapsedMilliseconds);
    } on DioException catch (e) {
      if (e.type == DioExceptionType.badCertificate) {
        return const ProbeResult.certificateRejected();
      }
      return ProbeResult.fault(e.type.name);
    }
  },
  logger: SdkLogger(logConfig),
);

final sdk = await FlslteSDK.initialize(
  baseUrl: panels.endpoints.first.baseUrl, // 旧入口仍需一个值
  panelType: panels.panelType ?? 'v2board',
  httpConfig: HttpConfig(dio: request.panelDio),
  tokenStore: SecureTokenStore(…),
  endpointResolver: resolver,               // 多地址模式
);
```

### 9.4 诊断面板

```dart
final diagnostics = await sdk.endpointDiagnostics();
// 只含端点健康，不含令牌/正文，可安全写入日志或附到反馈里。
for (final e in diagnostics.endpoints) {
  debugPrint('${e.id} ${e.state.name} fails=${e.consecutiveFailures}');
}
```

### 9.5 自动更新

```dart
final updateBytes = <int>[];  // 从远程配置链路取到的 app_update.json
final info = UpdateManager(
  fetch: hostFetch,
  logger: SdkLogger(logConfig),
  // 必须实现：Android 校验 APK 签名证书，Windows 校验 Authenticode。
  verifier: ClashPackageVerifier(),
).parseUpdateDocument(updateBytes);

final decision = UpdateChecker().evaluate(
  installed: AppVersion.tryParse(await hostAppVersion()),
  info: info,
);
if (decision.isForced) {
  // 低于 minimum_supported_version 或发布者置 force_update
  blockUiUntilUpdated();
}
```

> **默认验证器拒绝一切。** 不注入 `PackageVerifier` 时
> `DownloadManager` 会抛 `UpdateException`——这是刻意的：
> `app_update.json` 里的 SHA-256 与安装包同源，不能代替安装包签名验证。

---

## 10. 检查清单

- [ ] `HttpConfig(dio: ...)` 传入走代理的 Dio，**不是** SDK 自建
- [ ] **生产环境注入 keystore `TokenStore`**，`sdk.tokenSecurity != TokenSecurity.plaintext`
- [ ] `AuthException` 处理：捕获后登出跳登录页，或用 `AuthFailurePolicy.clearToken`
- [ ] 登录成功后调用 `subscription.getSubscribeUrl()`，把 URL 交给 FlClash 的 profile 动作
- [ ] 不重复实现订阅下载与 `subscription-userinfo` 解析
- [ ] UI 分支用 `capabilities`，不用 `panelType`
- [ ] 错误处理按异常类型，不按 HTTP 状态码
- [ ] `sdk.dispose()` 注册到 `ref.onDispose`
- [ ] 清理数据时一并清除面板地址与 token
- [ ] 用远程配置时：`panels.json` 必须经 `RemoteConfigManager` 验签后才交给 `PanelResolverFactory`
- [ ] 不注入 `PackageVerifier` 就调用 `UpdateManager.download` 会失败——这是预期行为
- [ ] 预发/生产的 `BootstrapConfig` 公钥与镜像列表匹配，私钥不入库
