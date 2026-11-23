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

SDK 会覆盖这几个字段，其余保持宿主设置：

- `baseUrl`
- `connectTimeout` / `receiveTimeout` / `sendTimeout`
- `responseType: ResponseType.plain`（SDK 自己解析信封）
- `contentType: application/json`、`Accept: application/json`

宿主 Dio 在 `sdk.dispose()` 时**不会被关闭**（`HttpClient.ownsDio == false`）。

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

---

## 8. 存储

| 数据 | 存储位置 | 键 |
|---|---|---|
| 访问令牌 | `shared_preferences` | `flslte.access_token` |
| 面板地址 / 类型 | FlClash 自己的 preferences | 自行定义 |

登出或清理数据时，除了 `sdk.logout()`，还需清掉面板地址，否则下次启动仍会尝试用旧地址初始化。

FlClash 有 `CommonAction.clearAppData` 之类的清理入口，记得把上述键一并加入。

---

## 9. 检查清单

- [ ] `HttpConfig(dio: ...)` 传入走代理的 Dio，**不是** SDK 自建
- [ ] 登录成功后调用 `subscription.getSubscribeUrl()`，把 URL 交给 FlClash 的 profile 动作
- [ ] 不重复实现订阅下载与 `subscription-userinfo` 解析
- [ ] UI 分支用 `capabilities`，不用 `panelType`
- [ ] 错误处理按异常类型，不按 HTTP 状态码
- [ ] `sdk.dispose()` 注册到 `ref.onDispose`
- [ ] 清理数据时一并清除面板地址与 token
