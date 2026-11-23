# flslte_sdk

[English](README_EN.md) | **简体中文**

面向 **XBoard** 与 **V2Board** 订阅面板的 Flutter SDK，覆盖账号相关能力：认证、用户资料、
订阅状态、套餐、订单、支付、优惠券、邀请返佣、公告、工单与知识库。

主要宿主为 [FlClash](https://github.com/chen08209/FlClash)。本包沿用宿主的工具链约束，
不引入宿主未携带的依赖。

```yaml
environment:
  sdk: '>=3.10.0 <4.0.0'
  flutter: '>=3.50.0'
```

## 目录

- [安装](#安装)
- [快速开始](#快速开始)
- [初始化参数](#初始化参数)
- [远程地址配置](#远程地址配置)
- [认证模型](#认证模型)
- [功能模块](#功能模块)
- [面板能力差异](#面板能力差异)
- [单位与格式化](#单位与格式化)
- [错误处理](#错误处理)
- [传输与代理](#传输与代理)
- [下单与支付流程](#下单与支付流程)
- [调试日志](#调试日志)
- [架构](#架构)
- [测试](#测试)
- [已知限制](#已知限制)
- [文档](#文档)

---

## 安装

```yaml
dependencies:
  flslte_sdk:
    path: ../flslte_sdk
```

本包无代码生成步骤。所有模型均为手写不可变类，因此 vendor 副本无需
`build_runner` 即可编译。

---

## 快速开始

```dart
import 'package:flslte_sdk/flslte_sdk.dart';

final sdk = await FlslteSDK.initialize(
  baseUrl: 'https://panel.example.com',
  panelType: 'xboard',
);

final config = await sdk.appConfig.getPublicConfig();
if (config.requiresEmailCode) {
  // 显示邮箱验证码输入框
}

final result = await sdk.login(email: email, password: password);
final subscription = await sdk.subscription.getSubscription();
print(subscription.subscribeUrl);

await sdk.dispose();
```

`initialize` 在 baseUrl 为空、面板类型不受支持、或使用明文地址且未显式放行时抛出
`ConfigException`。`dispose` 释放传输层并关闭认证状态流，应注册到宿主的生命周期，
例如 `ref.onDispose(sdk.dispose)`。

---

## 初始化参数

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

| 参数 | 含义 |
|---|---|
| `baseUrl` | 面板站点根地址，见[远程地址配置](#远程地址配置) |
| `panelType` | `xboard` 或 `v2board`，不区分大小写 |
| `httpConfig` | 超时、User-Agent、代理、宿主传输层 |
| `logConfig` | 日志级别，默认静默 |
| `messages` | 覆盖内置错误文案 |
| `storageMode` | `persistent` 或 `memory` |
| `language` | `Content-Language` 取值，同时决定内置文案语言 |
| `tokenStore` | 宿主提供的令牌持久化实现 |

`language` 支持 `zh-CN`、`zh-TW`、`en-US`、`ja-JP`、`vi-VN`、`ko-KR`、`fa-IR`。
未传 `messages` 时，`zh` 前缀使用中文文案，其余使用英文。

---

## 远程地址配置

`baseUrl` 填写**面板站点根地址**，不是 API 前缀：

```dart
baseUrl: 'https://panel.example.com'          // 正确
baseUrl: 'https://panel.example.com/api/v1'   // 错误：SDK 会自行拼接 /api/v1
```

该值会去除一个结尾斜杠。明文 `http://` 地址默认拒绝，因为每个请求都携带访问令牌：

```dart
final sdk = await FlslteSDK.initialize(
  baseUrl: 'http://192.168.1.10:8080',
  panelType: 'v2board',
  httpConfig: const HttpConfig.development(),
);
```

`HttpConfig.development()` 是唯一允许明文传输的预设。

---

## 认证模型

登录返回两个令牌，二者不可互换：

| 字段 | 含义 | 用途 |
|---|---|---|
| `auth_data` | API 访问令牌 | 附加到每个已认证请求 |
| `token` | 订阅密钥（32 位十六进制） | 仅拼接到订阅链接 |

`FlslteSDK.login` 与 `register` 会自动保存 `auth_data`。通过面板快速登录等外部途径
获得的令牌，使用 `adoptAccessToken` 接管。

授权头形式由面板固定，绝不根据令牌内容推断：

| 面板 | 请求头 |
|---|---|
| `xboard` | `Authorization: Bearer <auth_data>` |
| `v2board` | `Authorization: <auth_data>` |

会话状态通过流暴露：

```dart
sdk.authStateStream.listen((state) {
  if (state == AuthState.unauthenticated) {
    // 跳转登录页
  }
});
```

收到 `401` 或 `403` 时抛出 `AuthException`，**不会清除已存令牌**；登出策略由宿主决定。
两个面板均无登出端点，因此登出仅清理本地状态。

---

## 功能模块

每个模块通过 SDK 实例上的 getter 访问。

| Getter | 覆盖范围 |
|---|---|
| `sdk.auth` | 登录、注册、邮箱验证码、重置密码、一次性登录链接 |
| `sdk.user` | 用户资料、仪表盘计数、偏好设置、密码、会话、佣金划转 |
| `sdk.subscription` | 当前套餐与配额、订阅链接、流量记录、续期 |
| `sdk.plan` | 套餐目录 |
| `sdk.order` | 订单、结账、支付方式、优惠券 |
| `sdk.ticket` | 工单、提现申请 |
| `sdk.coupon` | 独立的优惠券校验 |
| `sdk.invite` | 邀请码、佣金记录、邀请链接 |
| `sdk.notice` | 公告 |
| `sdk.knowledge` | 知识库 |
| `sdk.appConfig` | 公开站点配置与登录后运行时配置 |

完整方法签名见 [`docs/INTEGRATION_GUIDE.md`](docs/INTEGRATION_GUIDE.md)。

---

## 面板能力差异

能力是声明的，而非推断的，因此宿主可以在调用失败前隐藏不支持的界面：

```dart
final caps = sdk.capabilities;
if (caps.supportsDeposit) {
  await sdk.order.createDepositOrder(amountCents: 1000);
}
```

| 能力 | xboard | v2board |
|---|---|---|
| `supportsDeposit` | ✗ | ✓ |
| `supportsAutoRenewal` | ✗ | ✓ |
| `supportsTelegramUnbind` | ✗ | ✓ |
| `supportsNewPeriod` | ✗ | ✓ |
| `exposesOnlineDevices` | ✗ | ✓ |
| `exposesSessionList` | ✓ | ✓ |
| `noticePageSize` | `5`（固定） | 由调用方决定 |

不支持的方法抛出 `UnsupportedOperationException`，且不会发出请求。
套餐续期还需面板本身允许：

```dart
final subscription = await sdk.subscription.getSubscription();
if (sdk.capabilities.supportsNewPeriod && subscription.allowNewPeriod) {
  await sdk.subscription.requestNewPeriod();
}
```

---

## 单位与格式化

| 类别 | 单位 | 字段命名 |
|---|---|---|
| 金额 | 整数**分** | `*Cents` |
| 用户流量 | 整数**字节** | `transferEnable`、`uploadBytes` 等 |
| 套餐容量 | **GB** | `*Gb` |
| 到期时间 | `DateTime?`，`null` 表示永久 | `expiredAt` |

两个面板的套餐价格序列化方式不同，SDK 统一归一为分，调用方无需按面板分支：

| 面板 | 线上格式 | 处理方式 |
|---|---|---|
| `xboard` | 整数分（`1800`） | `PriceFormat.cents` |
| `v2board` | 整数分（`1990`） | `PriceFormat.cents` |

通过 `getSubscribe` 拿到的原始 `Plan` 模型携带的是以元为单位的 `prices` map；
解码器会识别该形状并换算。

格式化辅助：

```dart
MoneyUnit.toDisplay(1990);                       // 19.9
TrafficFormatter.humanize(1073741824);           // '1.00 GB'
TrafficFormatter.usageRatio(total: t, used: u);  // 0.0 – 1.0
```

---

## 错误处理

SDK 抛出的所有异常均为 `FlslteException`：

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
  // 凭据被拒或令牌过期
} on ApiException catch (e) {
  showToast(e.message);   // 面板返回的本地化文案
} on FlslteException catch (e) {
  showToast(e.message);
}
```

V2Board 将所有业务失败以 HTTP 500 返回，因此响应由面板信封解析器判定成功与否，
而非状态码。宿主代码请按异常类型分支，不要依赖状态码。

内置文案提供中英两套。传入 `messages` 可覆盖任一套，或提供自定义翻译：

```dart
final sdk = await FlslteSDK.initialize(
  baseUrl: baseUrl,
  panelType: 'v2board',
  language: 'zh-CN',
  messages: const SdkErrorMessages().copyWith(
    unauthorized: '登录已失效，请重新登录',
  ),
);
```

---

## 传输与代理

SDK 自身不包含代理实现。已拥有代理链路的宿主注入自己的传输层，这是推荐的集成方式：

```dart
final sdk = await FlslteSDK.initialize(
  baseUrl: baseUrl,
  panelType: 'v2board',
  httpConfig: HttpConfig(dio: hostDio),   // 或宿主独占的专用 Dio
);
```

传入宿主 Dio 时，SDK **不会改动其 `BaseOptions`**，而是按请求下发自己的超时、
响应类型与请求头。其拦截器只作用于面板域名下的请求，宿主在同一实例上的其他流量
不受影响；`dispose` 时也不会关闭该实例。

若宿主希望传输层完全隔离，也可实现 `ProxyAdapter` 并传入 `proxyUrl`：

```dart
class ClashProxyAdapter implements ProxyAdapter {
  @override
  void attach(Dio dio, ProxyEndpoint endpoint) {
    // 将 dio 接入宿主自己的客户端
  }
}

final sdk = await FlslteSDK.initialize(
  baseUrl: baseUrl,
  panelType: 'xboard',
  httpConfig: const HttpConfig(proxyUrl: 'socks5://127.0.0.1:7890'),
);
```

`proxyUrl` 会被解析为 `ProxyEndpoint`，包含主机、端口与可选凭据。未提供适配器时直连。

---

## 下单与支付流程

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

`checkout` 的响应位于标准信封之外，SDK 会将其 `type` 字段映射为 `CheckoutResult`：

| `type` | 含义 |
|---|---|
| `-1` | 免费，已激活 |
| `0` | 二维码内容 |
| `1` | 跳转链接 |
| `2` | 已当场支付 |

`checkPaymentStatus` 是 `checkStatus` 的分类形式，适合轮询：当 `result.isSettled`
为真时停止。

---

## 调试日志

```dart
final sdk = await FlslteSDK.initialize(
  baseUrl: baseUrl,
  panelType: 'xboard',
  logConfig: const LogConfig(level: SdkLogLevel.debug),
);
```

日志记录请求方法、端点路径、状态码与响应结构类型。查询串会被丢弃，响应体从不记录，
因此通过 URL 查询参数传递的订阅令牌不会进入日志。

---

## 架构

```
lib/
├── flslte_sdk.dart              公开出口（只从这里 import）
└── src/
    ├── sdk/                     门面 + 资源装配
    ├── core/
    │   ├── config/              配置与常量
    │   ├── http/                单出口客户端、传输层、拦截器
    │   ├── auth/                令牌管理、存储契约、授权头形式
    │   ├── response/            统一信封与解析器接口
    │   ├── error/               异常体系与映射
    │   ├── logging/
    │   └── utils/               JSON 读取、价格与流量编解码
    ├── contracts/               每个能力一个接口
    ├── models/                  共享不可变模型
    └── panels/
        ├── panel_type.dart      xboard | v2board
        ├── panel_profile.dart   面板策略值对象
        ├── panel_registry.dart  唯一同时知道两个面板的文件
        ├── api_paths.dart       端点接口
        ├── xboard/              路径、信封解析、API 实现
        └── v2board/             同上
```

依赖方向单一：`sdk → panels → contracts → models`，以及 `panels → core`。
两个面板互不引用，`PanelRegistry` 是唯一交汇点。新增面板意味着新增一个
`panels/<name>/` 目录与注册表中的一个 `switch` 分支。

---

## 测试

```bash
flutter pub get
flutter analyze   # 无问题
flutter test      # 187 条
```

测试通过 `dio` 的 `HttpClientAdapter` 替身离线运行（`test/support/mock_adapter.dart`），
无需面板账号。

架构约束由测试强制执行，而非仅写在文档里：

- `test/arch/layering_test.dart` 锁定依赖方向与面板隔离。
- `test/arch/no_hardcoded_fields_test.dart` 拒绝内联的线上字段名、数字状态码与端点路径。
- `test/panels/endpoint_contract_test.dart` 对照 `test/panels/panel_routes.json` 校验
  SDK 调用的每个路径；该清单由 `tool/sync_routes.dart` 从面板路由文件生成。

CI 在每次 push 与 PR 时执行格式检查、静态分析与全量测试。

---

## 已知限制

- **令牌默认以明文存储。** `TokenStorageMode.persistent` 通过 `shared_preferences`
  写入。`sdk.tokenSecurity` 会如实返回 `plaintext` 供宿主提示用户；生产环境建议注入
  基于 keystore 的 `TokenStore`。
- **无证书固定。** 传输安全依赖平台 TLS。
- **无自动重试，无请求去重。** 幂等性无法通用保证，由调用方决定。
- **`401` 不会自动登出。** SDK 抛出 `AuthException` 并保留令牌，登出策略归宿主。
- **面板存在但 SDK 未封装的端点：** `checkLogin`（`getInfo` 已覆盖）、
  `telegram/getBotInfo`（仅 V2Board）、`redeemgiftcard`、`gift-card/*`、`server/fetch`。
- **CI 使用模拟传输层。** 不使用真实面板账号。

---

## 文档

| 文档 | 内容 |
|---|---|
| [`docs/INTEGRATION_GUIDE.md`](docs/INTEGRATION_GUIDE.md) | 完整接入指南：安装、参数、令牌、全部模块、模型字段、错误处理 |
| [`docs/FLCLASH_INTEGRATION.md`](docs/FLCLASH_INTEGRATION.md) | FlClash 专项接入：宿主传输层、Riverpod、登录到导入的完整流程 |
| [`docs/STANDARDS.md`](docs/STANDARDS.md) | 工程规范：依赖方向、命名、代码规模、禁止事项 |
| [`docs/README.md`](docs/README.md) | 按角色划分的阅读顺序 |
