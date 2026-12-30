# flslte_sdk 接入指南

> 面向接入方开发者。读完这一份即可完成集成，无需阅读 SDK 源码。
>
> 版本：1.0.0 · 支持面板：XBoard / V2Board

---

## 目录

1. [它是什么](#1-它是什么)
2. [安装](#2-安装)
3. [五分钟上手](#3-五分钟上手)
4. [初始化参数](#4-初始化参数)
5. [登录与令牌](#5-登录与令牌)
6. [令牌持久化（重要）](#6-令牌持久化重要)
7. [模块 API 速查](#7-模块-api-速查)
8. [核心模型字段](#8-核心模型字段)
9. [单位与格式化](#9-单位与格式化)
10. [错误处理](#10-错误处理)
11. [面板能力差异](#11-面板能力差异)
12. [代理接入](#12-代理接入)
13. [典型业务流](#13-典型业务流)
14. [常量与枚举](#14-常量与枚举)
15. [常见错误](#15-常见错误)

---

## 1. 它是什么

一个纯 Dart 的 **面板 HTTP API 客户端**。它把 XBoard / V2Board 两套不一致的接口封装成统一的强类型 Dart API。

### 它做什么

- 登录、注册、找回密码、邮箱验证码
- 用户信息、订阅状态、流量日志
- 套餐列表、下单、支付、优惠券
- 工单、公告、知识库、邀请佣金
- 两面板的协议差异（认证头、响应信封、价格单位）全部内部消化

### 它不做什么

| 不做 | 说明 |
|---|---|
| 不下载订阅内容 | 只返回订阅 URL，下载由你负责 |
| 不解析订阅文件 | 不解析 Clash/SingBox 配置 |
| 不管理代理 | 代理通过 `ProxyAdapter` 外部注入 |
| 不持久化业务数据 | 只持久化访问令牌 |
| 不含 UI | 纯逻辑，无 Widget |

**SDK 只负责「拿到数据」，不负责「呈现数据」。**

---

## 2. 安装

```yaml
dependencies:
  flslte_sdk:
    path: ../flslte_sdk        # 本地路径
```

若用 git：

```yaml
  flslte_sdk:
    git:
      url: <仓库地址>
      ref: main
```

### 环境要求

```yaml
environment:
  sdk: '>=3.10.0 <4.0.0'
  flutter: '>=3.50.0'
```

### 依赖说明

SDK 只有两个直接依赖：

| 依赖 | 用途 |
|---|---|
| `dio` | HTTP 传输 |
| `shared_preferences` | 令牌兜底存储 |

**无代码生成**（不用 `build_runner` / `freezed`），克隆后直接可编译。

---

## 3. 五分钟上手

```dart
import 'package:flslte_sdk/flslte_sdk.dart';

Future<void> demo() async {
  // 1. 初始化
  final sdk = await FlslteSDK.initialize(
    baseUrl: 'https://panel.example.com',
    panelType: 'xboard',        // 或 'v2board'
  );

  // 2. 读公开配置（登录页需要）
  final config = await sdk.appConfig.getPublicConfig();
  print('需要邮箱验证: ${config.requiresEmailCode}');
  print('需要邀请码: ${config.requiresInviteCode}');

  // 3. 登录（内部已保存令牌）
  final auth = await sdk.login(
    email: 'user@example.com',
    password: 'secret123',
  );
  print('是否管理员: ${auth.isAdmin}');

  // 4. 读订阅
  final sub = await sdk.subscription.getSubscription();
  print('套餐: ${sub.plan?.name}');
  print('剩余流量: ${TrafficFormatter.humanize(sub.remainingBytes)}');
  print('订阅链接: ${sub.subscribeUrl}');

  // 5. 释放
  await sdk.dispose();
}
```

> ⚠️ **生产环境必须传入 `tokenStore`（平台密钥库实现）**。上面的示例没传，
> 令牌会以明文写入 `shared_preferences`，SDK 也会为此记录 warning 日志。
> 见第 6 节。

---

## 4. 初始化参数

```dart
final sdk = await FlslteSDK.initialize(
  baseUrl: 'https://panel.example.com',   // 必填，不带 /api
  panelType: 'xboard',                    // 必填，xboard 或 v2board
  httpConfig: const HttpConfig(),         // 可选，传输配置
  logConfig: const LogConfig(),           // 可选，日志
  messages: const SdkErrorMessages(),     // 可选，文案覆盖
  storageMode: TokenStorageMode.persistent, // 可选，见第 6 节
  language: 'zh-CN',                      // 可选，Content-Language
  tokenStore: null,                       // 可选，自定义令牌存储
  authFailurePolicy: AuthFailurePolicy.keepToken, // 可选，401/403 策略
);
```

### 参数详情

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `baseUrl` | `String` | 必填 | 面板根地址。**不要**带 `/api`，SDK 自己拼 |
| `panelType` | `String` | 必填 | 仅接受 `xboard` / `v2board`，大小写不敏感 |
| `language` | `String?` | `zh-CN` | 支持 zh-CN / zh-TW / en-US / ja-JP / vi-VN / ko-KR / fa-IR |
| `authFailurePolicy` | `AuthFailurePolicy` | `keepToken` | `clearToken` 时，`401`/`403` 会先清除令牌并广播未登录，再抛 `AuthException` |

### HttpConfig

```dart
const HttpConfig(
  userAgent: 'MyApp/1.0',          // 默认 FlSlteSDK/1.0
  proxyUrl: 'socks5://127.0.0.1:7890',
  connectTimeout: Duration(seconds: 30),
  receiveTimeout: Duration(seconds: 30),
  sendTimeout: Duration(seconds: 30),
  dio: null,                        // 注入宿主 Dio，见第 12 节
  allowInsecureBaseUrl: false,      // http:// 需显式开启
  enableAutoDeobfuscation: true,    // 反混淆反代前缀
  obfuscationPrefix: null,          // 混淆标记，如 'OBFS_xxx_'
);
```

### LogConfig

```dart
const LogConfig(
  level: SdkLogLevel.none,   // none / error / warning / info / debug
  usePrint: false,           // true 用 print，false 用 dart:developer
);
```

生产环境保持 `none`。日志**不会**输出请求体，URI 只记 path（不含 query），令牌不会进日志。

### 初始化会抛的异常

| 异常 | 触发条件 |
|---|---|
| `ConfigException` | `baseUrl` 为空 / 不是完整 URL / 用 `http://` 未开启 `allowInsecureBaseUrl` / 语言不支持 |

---

## 5. 登录与令牌

### 5.1 两个令牌，别搞混

登录返回 `AuthResult`，含**两个**令牌：

| 字段 | 用途 | 存哪里 |
|---|---|---|
| `accessToken` | **API 访问凭证**（对应服务端 `auth_data`） | 交给 SDK 自动管理 |
| `subscriptionToken` | **订阅密钥**（32 位 hex，对应服务端 `token`） | 你自行决定是否需要 |

> ⚠️ **`subscriptionToken` 绝对不能当访问凭证用**，它只能拼订阅链接。SDK 内部严格区分。

### 5.2 登录

```dart
// 推荐：用门面方法，内部自动保存令牌
final auth = await sdk.login(email: email, password: password);

// 或分两步（需要自定义处理时）
final result = await sdk.auth.login(email: email, password: password);
await sdk.adoptAccessToken(result.accessToken);
```

### 5.3 注册

```dart
final auth = await sdk.register(
  email: email,
  password: password,
  emailCode: code,            // config.requiresEmailCode 为 true 时必填
  inviteCode: invite,         // config.requiresInviteCode 为 true 时必填
  captcha: CaptchaAnswer.recaptcha(token),  // 见下
);
```

注册成功会**自动登录**并保存令牌。

### 5.4 人机验证

根据 `config.captchaType` 选择：

```dart
CaptchaAnswer.recaptcha(token)      // captcha_type = 'recaptcha'
CaptchaAnswer.recaptchaV3(token)    // captcha_type = 'recaptcha-v3'
CaptchaAnswer.turnstile(token)      // captcha_type = 'turnstile'
```

### 5.5 邮箱验证码

```dart
await sdk.auth.sendEmailVerifyCode(
  email: email,
  captcha: CaptchaAnswer.recaptcha(token),
  isPasswordReset: false,   // V2Board 用来区分注册/找回场景
);
```

### 5.6 找回密码

```dart
await sdk.auth.resetPassword(
  email: email,
  emailCode: code,
  newPassword: newPassword,
);
```

### 5.7 登录态

```dart
sdk.isAuthenticated          // bool，当前是否已登录
sdk.authState                // AuthState 枚举
sdk.accessToken              // 内存中的令牌，null 表示未登录

// 监听状态变化（适合驱动路由）
sdk.authStateStream.listen((state) {
  if (state == AuthState.unauthenticated) {
    // 跳登录页
  }
});
```

### 5.8 重启后恢复会话

SDK 启动时**自动**从存储读取令牌并恢复 `AuthState`。无需手动操作。

如果要校验令牌是否仍有效：

```dart
final valid = await sdk.user.validateToken();
if (!valid) {
  await sdk.logout();
}
```

### 5.9 登出

```dart
await sdk.logout();
```

只清本地状态。**两个面板都没有 logout 端点**，服务端令牌自然过期。

### 5.10 快速登录链接

```dart
final url = await sdk.auth.createQuickLoginUrl(redirect: 'dashboard');
// 拿到形如 https://panel.com/#/login?verify=xxx&redirect=dashboard
```

> 需要携带令牌调用，所以必须**已登录**。

---

## 6. 令牌持久化（重要）

### 6.1 三种等级

```dart
enum TokenSecurity {
  memoryOnly,         // 不落盘，进程结束即失效
  plaintext,          // 明文写入 app 私有目录
  platformKeystore,   // 平台密钥库加密（Android Keystore / iOS Keychain / Windows DPAPI）
}
```

### 6.2 SDK 的默认行为

不传 `tokenStore` 时：

| `storageMode` | 实际等级 | 安全性 |
|---|---|---|
| `TokenStorageMode.persistent`（默认） | `plaintext` | ⚠️ 明文，仅适合测试 |
| `TokenStorageMode.memory` | `memoryOnly` | 安全但重启需重新登录 |

明文默认值生效时 SDK 会输出 warning 日志（需把 `logConfig.level` 调到
`warning` 及以上才可见）。**商业客户端不要依赖这个默认值。**

### 6.3 生产环境必须注入自定义存储

```dart
// 1. 实现 TokenStore
class MySecureStore implements TokenStore {
  @override
  TokenSecurity get security => TokenSecurity.platformKeystore;

  @override
  Future<String?> read() async {
    // 从平台密钥库读取
  }

  @override
  Future<void> write(String token) async {
    // 写入平台密钥库；失败必须抛异常
  }

  @override
  Future<void> clear() async {
    // 删除
  }
}

// 2. 注入
final sdk = await FlslteSDK.initialize(
  baseUrl: baseUrl,
  panelType: 'xboard',
  tokenStore: MySecureStore(),
);
```

### 6.4 契约要求

| 要求 | 说明 |
|---|---|
| `write` 失败必须抛异常 | 否则调用方以为会话能持久化，重启后才发现丢失 |
| `security` 如实报告 | 宿主据此决定是否提示用户 |
| 不写日志 | 令牌是机密，禁止出现在任何日志 |

### 6.5 查询当前等级

```dart
if (sdk.tokenSecurity == TokenSecurity.plaintext) {
  // 提示用户或改用 memoryOnly
}
```

### 6.6 Android 实现参考

#### 依赖

```kotlin
// android/build.gradle.kts
dependencies {
    implementation("androidx.security:security-crypto:1.1.0-alpha06")
}
// minSdk = 23
```

#### 存储层

`androidx.security:security-crypto` 的 `EncryptedSharedPreferences`：主密钥由 Android Keystore 保管，**不出 TEE**；文件落盘为 AES256-GCM 密文，键名为 AES256-SIV。

```kotlin
val masterKey = MasterKey.Builder(context)
    .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
    .build()

val prefs = EncryptedSharedPreferences.create(
    context, "secure_token", masterKey,
    PrefKeyEncryptionScheme.AES256_SIV,
    PrefValueEncryptionScheme.AES256_GCM
)
```

#### 可用性探测（重要）

部分精简 ROM 不提供可用的 `AndroidKeyStore` provider，必须**先探测再持久化**，否则会静默失败或抛异常：

```kotlin
fun isKeystoreAvailable(): Boolean {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
    return try {
        KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        true
    } catch (e: Exception) {
        false
    }
}
```

#### 方法通道

```kotlin
// Channel: io.material.plugins/secure_token
class SecureTokenPlugin : FlutterPlugin, MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "isAvailable" -> result.success(isKeystoreAvailable())
            "read"   -> result.success(store().getString(key(call), null))
            "write"  -> result.success(store().edit().putString(key(call),
                            call.argument<String>("value")).commit())
            "delete" -> result.success(store().edit().remove(key(call)).commit())
            else     -> result.notImplemented()
        }
    }
}
```

> 用 `commit()` 而非 `apply()`：需要同步返回成功与否，好让 Dart 侧在失败时抛异常。

#### Dart 侧实现

```dart
class KeystoreTokenStore implements TokenStore {
  static const _channel = MethodChannel('io.material.plugins/secure_token');
  static const _key = 'panel_access_token';

  @override
  TokenSecurity get security => TokenSecurity.platformKeystore;

  @override
  Future<String?> read() async {
    final token = await _channel.invokeMethod<String>('read', {'key': _key});
    return token == null || token.isEmpty ? null : token;
  }

  @override
  Future<void> write(String token) async {
    final ok = await _channel.invokeMethod<bool>(
      'write', {'key': _key, 'value': token},
    );
    if (ok != true) throw StateError('keystore rejected the token write');
  }

  @override
  Future<void> clear() async {
    await _channel.invokeMethod<bool>('delete', {'key': _key});
  }
}
```

#### 其他平台

| 平台 | 加密后端 | 备注 |
|---|---|---|
| Android | `EncryptedSharedPreferences` | 上面的实现 |
| iOS / macOS | Keychain | 用 `Security` framework，`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` |
| Windows | DPAPI | `CryptProtectData`，用登录凭证派生密钥 |
| Linux | libsecret | 依赖 Secret Service；无 GNOME Keyring / KWallet 时**须降级**为 `memoryOnly` |

Windows 与 Linux 各自需要一份方法通道实现；未实现前保持 `TokenStorageMode.memory`。

---

## 7. 模块 API 速查

所有模块通过 `sdk.xxx` 访问。方法均返回 `Future`，失败抛 `FlslteException`。

### 7.1 `sdk.auth` — 认证

| 方法 | 返回 | 说明 |
|---|---|---|
| `login({email, password})` | `AuthResult` | 不自动保存令牌 |
| `register({email, password, emailCode?, inviteCode?, captcha?})` | `AuthResult` | 不自动保存令牌 |
| `sendEmailVerifyCode({email, captcha?, isPasswordReset?})` | `void` | 6 位验证码 |
| `resetPassword({email, emailCode, newPassword})` | `void` | 找回密码 |
| `createQuickLoginUrl({redirect?})` | `String` | 需已登录 |

### 7.2 `sdk.user` — 账户

| 方法 | 返回 | 说明 |
|---|---|---|
| `getInfo()` | `UserInfo` | 用户资料 |
| `getStat()` | `UserStat` | 待付订单 / 未关工单 / 邀请数 |
| `validateToken()` | `bool` | 令牌是否仍有效，不抛异常 |
| `updatePreferences(UserPreferences)` | `void` | 提醒开关、自动续费 |
| `changePassword({oldPassword, newPassword})` | `void` | 改密码 |
| `resetSubscriptionToken()` | `String` | 重置订阅密钥，返回新订阅 URL |
| `getSessions()` | `List<UserSession>` | 活跃会话 |
| `removeSession(String sessionId)` | `void` | 踢掉某会话 |
| `transferCommissionToBalance({amountCents})` | `void` | 佣金转余额 |
| `unbindTelegram()` | `void` | **仅 V2Board**，XBoard 抛 `UnsupportedOperationException` |

`UserPreferences`：

```dart
const UserPreferences(
  remindExpire: true,     // 到期提醒
  remindTraffic: true,    // 流量提醒
  autoRenewal: false,     // 自动续费（仅 V2Board）
);
```

### 7.3 `sdk.subscription` — 订阅

| 方法 | 返回 | 说明 |
|---|---|---|
| `getSubscription()` | `Subscription` | 套餐、流量、订阅 URL |
| `getSubscribeUrl()` | `String` | 只要 URL；为空时抛异常 |
| `getTrafficLog()` | `List<TrafficRecord>` | 本月流量明细 |

### 7.4 `sdk.plan` — 套餐

| 方法 | 返回 | 说明 |
|---|---|---|
| `getPlans()` | `List<Plan>` | 当前用户可购套餐 |
| `getPlan(int id)` | `Plan?` | 单个套餐，不可用时返回 null |

### 7.5 `sdk.order` — 订单与支付

| 方法 | 返回 | 说明 |
|---|---|---|
| `getOrders({status?})` | `List<Order>` | `status` 见 `OrderStatus` |
| `getOrder(String tradeNo)` | `Order` | 订单详情 |
| `createOrder({planId, period, couponCode?})` | `String` | 返回 tradeNo |
| `createDepositOrder({amountCents})` | `String` | **仅 V2Board** 充值 |
| `checkout({tradeNo, paymentMethodId?, stripeToken?})` | `CheckoutResult` | 发起支付 |
| `checkStatus(String tradeNo)` | `int` | 原始状态码 |
| `checkPaymentStatus(String tradeNo)` | `PaymentStatusResult` | 带语义的状态 |
| `watchPaymentStatus(tradeNo, {interval?, maxAttempts?, cancelToken?})` | `Stream<PaymentStatusResult>` | 轮询到终态自动关闭的流 |
| `cancelOrder(String tradeNo)` | `void` | 仅待支付可取消 |
| `getPaymentMethods()` | `List<PaymentMethod>` | 可用支付方式 |
| `checkCoupon({code, planId?, period?})` | `Coupon` | 校验优惠券 |

### 7.6 `sdk.coupon` — 优惠券

| 方法 | 返回 |
|---|---|
| `check({code, planId?, period?})` | `Coupon` |

与 `sdk.order.checkCoupon` 等价，单独列出便于优惠券输入框实时校验。

### 7.7 `sdk.ticket` — 工单

| 方法 | 返回 | 说明 |
|---|---|---|
| `getTickets()` | `List<Ticket>` | 列表 |
| `getTicket(int id)` | `TicketDetail` | 详情含消息 |
| `createTicket({subject, message, level})` | `void` | `level` 0/1/2 |
| `replyTicket({id, message})` | `void` | |
| `closeTicket(int id)` | `void` | |
| `requestWithdrawal({method, account})` | `void` | 开提现工单 |

### 7.8 `sdk.invite` — 邀请与佣金

| 方法 | 返回 | 说明 |
|---|---|---|
| `getSummary()` | `InviteSummary` | 邀请码 + 统计 |
| `createCode()` | `InviteSummary` | 生成新码后返回刷新结果 |
| `getCommissionRecords({page, pageSize})` | `List<CommissionRecord>` | 佣金明细 |
| `buildInviteLink()` | `String` | 带邀请码的注册链接 |
| `requestWithdrawal({method, account})` | `void` | 提现 |
| `transferToBalance({amountCents})` | `void` | 佣金转余额 |

### 7.9 `sdk.notice` — 公告

| 方法 | 返回 | 说明 |
|---|---|---|
| `getNotices({page, pageSize})` | `List<Notice>` | XBoard 固定每页 5 条，`pageSize` 被忽略 |

### 7.10 `sdk.knowledge` — 知识库

| 方法 | 返回 | 说明 |
|---|---|---|
| `getArticles({language, keyword?})` | `Map<String, List<KnowledgeArticle>>` | 按分类分组 |
| `getArticle(int id)` | `KnowledgeArticle` | 含 HTML 正文 |

`language` 必填，传 `'zh-CN'` 之类。

### 7.11 `sdk.appConfig` — 站点配置

| 方法 | 返回 | 说明 |
|---|---|---|
| `getPublicConfig()` | `AppConfig` | 登录前，判断验证码/邀请码 |
| `getUserConfig()` | `UserConfig` | 登录后，货币、提现方式等 |

---

## 8. 核心模型字段

### 8.1 `Subscription`

```dart
final int uploadBytes;              // 已用上传（字节）
final int downloadBytes;            // 已用下载（字节）
final int transferEnableBytes;      // 总流量（字节）
final String subscribeUrl;          // 订阅链接（服务端生成）
final int? planId;
final String? email;
final String? subscriptionToken;    // 订阅密钥
final DateTime? expiredAt;          // null = 长期有效
final DateTime? nextResetAt;
final int? deviceLimit;
final int? speedLimitMbps;
final int? resetDaysRemaining;
final int? onlineDevices;           // 仅 V2Board
final Plan? plan;

// 派生
int get usedBytes;                  // upload + download
int get remainingBytes;             // 剩余，不小于 0
double get usageRatio;              // 0.0 – 1.0
bool get isExpired;
bool get hasQuota;
bool get isUnlimitedSpeed;
double get transferEnableGb;
```

### 8.2 `UserInfo`

```dart
final String email;
final int transferEnable;           // 字节
final bool banned;
final bool remindExpire;
final bool remindTraffic;
final int balanceCents;             // 分
final int commissionBalanceCents;   // 分
final String uuid;                  // 节点认证 UUID，不要展示
final String avatarUrl;
final DateTime? lastLoginAt;
final DateTime? createdAt;
final DateTime? expiredAt;
final int? planId;
final int? discountPercent;
final double? commissionRate;
final String? telegramId;
final bool autoRenewal;             // 仅 V2Board
```

### 8.3 `Plan`

```dart
final int id;
final String name;
final int transferEnableGb;         // GB
final bool show;
final bool sell;
final bool renewalEnabled;
final int resetTrafficMethod;       // 见 ResetTrafficMethod
final int? groupId;
final List<String> tags;
final String? content;              // 富文本
final int? speedLimitMbps;
final int? deviceLimit;
final int? capacityLimit;           // 剩余名额；0 = 售罄
final int? sort;

// 价格（全部为「分」）
final int? monthlyCents;
final int? quarterlyCents;
final int? halfYearlyCents;
final int? yearlyCents;
final int? twoYearlyCents;
final int? threeYearlyCents;
final int? onetimeCents;
final int? resetTrafficCents;

bool get isSoldOut;
bool get hasAnyPrice;
Map<String, int> get pricesByPeriod;  // 周期 → 分，只含可购周期
```

### 8.4 `Order`

```dart
final String tradeNo;               // 唯一标识
final int status;                   // 见 OrderStatus
final int type;                     // 见 OrderType
final String period;                // 见 OrderPeriod
final int totalAmountCents;
final DateTime? createdAt;
final int? id;                      // V2Board 列表接口不返回
final int? planId;
final int? paymentId;
final int? couponId;
final int? balanceAmountCents;
final int? handlingAmountCents;
final int? discountAmountCents;
final int? surplusAmountCents;
final int? surplusCreditCents;
final DateTime? paidAt;
final Plan? plan;

bool get isPending;
bool get isOpen;
bool get isTerminal;
bool get isPaid;
bool get isDeposit;
```

### 8.5 `CheckoutResult`

```dart
final int type;          // 见 CheckoutType
final Object? payload;   // 二维码内容 / 跳转 URL / bool

bool get isFree;             // type == -1，已开通
bool get isQrCode;           // type == 0，渲染二维码
bool get isRedirect;         // type == 1，跳转
bool get isSynchronousPaid;  // type == 2，已支付
bool get isSettled;          // free 或 synchronousPaid
String? get target;          // payload 是字符串时取值
```

---

## 9. 单位与格式化

### 9.1 三套单位

| 类别 | 单位 | 字段命名 | 示例 |
|---|---|---|---|
| 金额 | **分**（int） | `*Cents` | `1800` = ¥18.00 |
| 用户流量 | **字节**（int） | `transferEnable` / `*Bytes` | `107374182400` = 100 GB |
| 套餐容量 | **GB**（int） | `*Gb` | `1000` = 1000 GB |

### 9.2 换算工具

```dart
// 金额：分 ↔ 显示值
MoneyUnit.toDisplay(1800);        // 18.0
MoneyUnit.fromDisplay(18.0);      // 1800

// 流量：格式化
TrafficFormatter.humanize(1073741824);          // '1.00 GB'
TrafficFormatter.humanize(1536, fractionDigits: 1); // '1.5 KB'

// 流量：计算
TrafficFormatter.remaining(total: 100, used: 40);   // 60
TrafficFormatter.usageRatio(total: 100, used: 40);  // 0.4

// 订阅是否可用
TrafficFormatter.isUsable(
  banned: sub.ban /* 见 UserInfo.banned */,
  total: sub.transferEnableBytes,
  expiredAt: sub.expiredAt,
);
```

### 9.3 时间

所有时间字段是 `DateTime?`：

- `null` 表示**未设置**，业务上等价于「长期有效」（如 `expiredAt`）
- 服务端原始 `0` / `null` / `''` 都会被统一转成 `null`

---

## 10. 错误处理

### 10.1 异常体系

```
FlslteException               基类，含 message + statusCode
├── ConfigException           配置非法
├── NetworkException          网络不可达
├── RequestTimeoutException   超时
├── RequestCancelledException 已取消
├── CertificateException      证书校验失败
├── AuthException             未授权 / 令牌失效（HTTP 401、403）
├── ApiException              业务失败（HTTP 4xx/5xx）
├── EnvelopeException         响应体无法解析
└── UnsupportedOperationException  当前面板不支持
```

### 10.2 捕获示例

```dart
try {
  await sdk.login(email: email, password: password);
} on AuthException catch (e) {
  // 凭证错误或令牌失效
  showToast(e.message);
} on ApiException catch (e) {
  // 面板业务错误。e.message 通常是服务端返回的本地化文案
  showToast(e.message);
  // e.statusCode 是 HTTP 状态码
} on NetworkException {
  showToast('网络不可用');
} on FlslteException catch (e) {
  showToast(e.message);
}
```

### 10.3 关键注意

| 注意点 | 说明 |
|---|---|
| **不要用 HTTP 状态码分类** | V2Board 把所有业务错误返回 HTTP 500 |
| `e.message` 可直接展示 | 已是服务端本地化文案（受 `Content-Language` 影响） |
| 401/403 默认不自动登出 | 默认只抛异常，令牌保留；传 `authFailurePolicy: AuthFailurePolicy.clearToken` 让 SDK 清令牌并广播未登录，或自行捕获 `AuthException` 后调用 `sdk.logout()` 并跳转登录页 |

### 10.4 文案覆盖

```dart
final sdk = await FlslteSDK.initialize(
  baseUrl: baseUrl,
  panelType: 'xboard',
  messages: const SdkErrorMessages(
    unauthorized: '请重新登录',
    networkUnreachable: '网络连接失败',
  ),
);
```

---

## 11. 面板能力差异

**用 `capabilities` 判断，不要用 `panelType` 字符串判断。**

```dart
final caps = sdk.capabilities;
```

| 属性 | XBoard | V2Board | 用法 |
|---|---|---|---|
| `supportsDeposit` | ✗ | ✓ | 是否显示充值入口 |
| `supportsAutoRenewal` | ✗ | ✓ | 是否显示自动续费开关 |
| `supportsTelegramUnbind` | ✗ | ✓ | 是否显示解绑按钮 |
| `supportsNewPeriod` | ✗ | ✓ | 流量用尽后续期 |
| `exposesOnlineDevices` | ✗ | ✓ | 是否显示在线设备数 |
| `exposesSessionList` | ✓ | ✓ | 会话管理 |
| `supportsGiftCard` | ✓ | ✓ | `sdk.user.redeemGiftCard(code:)`；成功仅认 `{data: true}` |
| `noticePageSize` | `5`（固定） | `null`（可指定） | 公告分页 |

调用不支持的方法会抛 `UnsupportedOperationException`。

---

## 12. 代理接入

SDK 不绑定任何代理实现。

### 12.1 方案一：注入宿主 Dio（推荐）

已有自己的 Dio（带代理）时：

```dart
final sdk = await FlslteSDK.initialize(
  baseUrl: baseUrl,
  panelType: 'xboard',
  httpConfig: HttpConfig(dio: myExistingDio),
);
```

SDK 会：
- **不修改**宿主 Dio 的 `BaseOptions`（宿主 `baseUrl` 原样保留；SDK 用自己的地址拼
  绝对 URL 发送）
- 按请求覆盖超时、`responseType: ResponseType.plain`、`contentType`/`Accept`
- 只对**面板域名下**的请求注入令牌；面板请求上残留的宿主 `Authorization` 会被替换，
  宿主发往其他域名的请求**原样通过**（包括其 `Authorization` 头与响应体）
- 追加自己的拦截器，`dispose()` 时**精确移除**，同一 Dio 上重复 `initialize` 不叠加
- `dispose()` 时**不关闭**宿主 Dio

忽略 `proxyUrl`（宿主自己管）；`obfuscationPrefix` 仍对面板响应生效。

### 12.2 方案二：实现 ProxyAdapter（当前未开放到 `initialize`）

`ProxyAdapter` 契约存在，但入口仅内部可达；`FlslteSDK.initialize` **没有** `proxyAdapter` 参数。

```dart
// 契约定义（供参考）
abstract interface class ProxyAdapter {
  void attach(Dio dio, ProxyEndpoint endpoint);
}
```

**如果必须用这个方案**：走方案一，把配置好代理的 Dio 通过 `HttpConfig(dio:)` 传进来，效果等价且更直接。

`ProxyEndpoint.parse()` 仍可单独使用，用于解析代理字符串：

```dart
final endpoint = ProxyEndpoint.parse('socks5://user:pass@127.0.0.1:7890');
print('${endpoint!.host}:${endpoint.port}');
```

### 12.3 代理地址格式

`proxyUrl` 支持：

```
socks5://user:pass@host:port
socks5://host:port
http://host:port
host:port
```

解析结果可从 `ProxyEndpoint.parse()` 获取（含 `host` / `port` / `username` / `password`）。

---

## 13. 典型业务流

### 13.1 登录 → 自动导入订阅

```dart
final sdk = await FlslteSDK.initialize(baseUrl: baseUrl, panelType: 'xboard');

await sdk.login(email: email, password: password);

final url = await sdk.subscription.getSubscribeUrl();
if (url.isEmpty) {
  throw StateError('面板没有返回订阅链接');
}

// 把 url 交给你的订阅管理器去下载
await myProfileManager.addFromUrl(url);
```

### 13.2 购买套餐

```dart
// 1. 看套餐
final plans = await sdk.plan.getPlans();
final plan = plans.first;
final periods = plan.pricesByPeriod;   // {month_price: 1800, year_price: 18000}

// 2. 校验优惠券（可选）
if (couponCode.isNotEmpty) {
  final coupon = await sdk.coupon.check(
    code: couponCode,
    planId: plan.id,
    period: OrderPeriod.monthly,
  );
  print('-${MoneyUnit.toDisplay(coupon.discountFor(periods[OrderPeriod.monthly]!))}');
}

// 3. 下单
final tradeNo = await sdk.order.createOrder(
  planId: plan.id,
  period: OrderPeriod.monthly,
  couponCode: couponCode,
);

// 4. 选支付方式
final methods = await sdk.order.getPaymentMethods();

// 5. 发起支付
final checkout = await sdk.order.checkout(
  tradeNo: tradeNo,
  paymentMethodId: methods.first.id,
);

switch (checkout) {
  case _ when checkout.isQrCode:
    renderQr(checkout.target!);
  case _ when checkout.isRedirect:
    launchUrl(Uri.parse(checkout.target!));
  case _ when checkout.isSettled:
    await refreshSubscription();
}

// 6. 轮询状态：终态自动结束；也可用 checkPaymentStatus 自己写循环
final settled = await sdk.order
    .watchPaymentStatus(
      tradeNo,
      interval: const Duration(seconds: 3),
      maxAttempts: 60,
    )
    .where((status) => status.isSettled)
    .first;
print('支付完成: ${settled.isPaid}');
```

### 13.3 充值（仅 V2Board）

```dart
if (sdk.capabilities.supportsDeposit) {
  final tradeNo = await sdk.order.createDepositOrder(amountCents: 10000);
  // 后续与套餐购买相同
}
```

### 13.4 提交工单

```dart
await sdk.ticket.createTicket(
  subject: '无法连接节点',
  message: '香港节点全部超时',
  level: TicketLevel.medium,
);

final tickets = await sdk.ticket.getTickets();
final detail = await sdk.ticket.getTicket(tickets.first.id);
for (final msg in detail.messages) {
  print('${msg.isMine ? "我" : "客服"}: ${msg.body}');
}
```

> 面板限制：同一用户只能有**一个未关闭**工单。

---

## 14. 常量与枚举

### 14.1 订单周期 `OrderPeriod`

```dart
OrderPeriod.monthly        // 'month_price'
OrderPeriod.quarterly      // 'quarter_price'
OrderPeriod.halfYearly     // 'half_year_price'
OrderPeriod.yearly         // 'year_price'
OrderPeriod.twoYearly      // 'two_year_price'
OrderPeriod.threeYearly    // 'three_year_price'
OrderPeriod.onetime        // 'onetime_price'
OrderPeriod.resetTraffic   // 'reset_price'
OrderPeriod.deposit        // 'deposit'（仅 V2Board 充值）

OrderPeriod.purchasable    // 可购买周期的列表
OrderPeriod.all            // 含 deposit
```

### 14.2 订单状态 `OrderStatus`

```dart
OrderStatus.pending      // 0 待支付
OrderStatus.processing   // 1 开通中
OrderStatus.cancelled    // 2 已取消
OrderStatus.completed    // 3 已完成
OrderStatus.discounted   // 4 已折抵

OrderStatus.terminal     // 终态列表
OrderStatus.blocking     // 阻塞下单的状态
OrderStatus.isPaid(int)  // 是否已付
```

### 14.3 订单类型 `OrderType`

```dart
OrderType.purchase      // 1 新购
OrderType.renewal       // 2 续费
OrderType.upgrade       // 3 升级
OrderType.trafficReset  // 4 流量重置
OrderType.deposit       // 9 充值（仅 V2Board）
```

### 14.4 支付指令 `CheckoutType`

```dart
CheckoutType.free             // -1 无需支付
CheckoutType.qrCode           //  0 二维码
CheckoutType.redirect         //  1 跳转
CheckoutType.synchronousPaid  //  2 已同步支付
```

### 14.5 支付状态 `PaymentStatus`

```dart
PaymentStatus.pending
PaymentStatus.processing
PaymentStatus.paid
PaymentStatus.cancelled
PaymentStatus.superseded
PaymentStatus.unknown
```

### 14.6 工单

```dart
TicketStatus.opening    // 0
TicketStatus.closed     // 1
TicketLevel.low         // 0
TicketLevel.medium      // 1
TicketLevel.high        // 2
```

### 14.7 优惠券类型 `CouponType`

```dart
CouponType.fixedAmount  // 1 固定金额（value 为分）
CouponType.percentage   // 2 百分比（value 为百分数）
```

### 14.8 流量重置方式 `ResetTrafficMethod`

```dart
ResetTrafficMethod.followSystem      // -1 跟随系统（SDK 对 null 的映射）
ResetTrafficMethod.firstDayOfMonth   //  0 每月 1 号
ResetTrafficMethod.monthly           //  1 按月
ResetTrafficMethod.never             //  2 不重置
ResetTrafficMethod.firstDayOfYear    //  3 每年 1 月 1 日
ResetTrafficMethod.yearly            //  4 按年
```

---

## 15. 常见错误

| 现象 | 原因 | 解决 |
|---|---|---|
| `ConfigException: baseUrl 必须是 https` | 用了 `http://` | 换 https，或开发期设 `HttpConfig(allowInsecureBaseUrl: true)` |
| `ConfigException: panelType 仅支持...` | 传了 `xv2b` 等 | 只能 `xboard` / `v2board` |
| 登录成功但后续全部 401 | 用了 `subscriptionToken` 当凭证 | 用 `sdk.login()` 或 `adoptAccessToken(accessToken)` |
| `AuthException: 未登录或登陆已过期` | 令牌失效 | `validateToken()` 后决定是否重新登录 |
| 价格显示放大 100 倍 | 把「分」当「元」 | 用 `MoneyUnit.toDisplay(cents)` |
| `capacityLimit == 0` 但仍显示可购 | 未判断售罄 | 用 `plan.isSoldOut` |
| `UnsupportedOperationException` | 调了当前面板不支持的方法 | 先判断 `sdk.capabilities` |
| 公告 `pageSize` 不生效 | XBoard 固定 5 条 | 正常行为，见 `capabilities.noticePageSize` |
| 订阅 URL 为空 | 用户未订阅或已过期 | 先判断 `subscription.isExpired` / `hasQuota` |
| 日志里有 `•` 乱码 | 明文密码输入框 | 与你无关，是控制台字体 |

---

## 附录：完整 API 索引

| 模块 | 方法数 | 说明 |
|---|---|---|
| `sdk.auth` | 5 | 登录注册找回 |
| `sdk.user` | 10 | 账户与会话 |
| `sdk.subscription` | 3 | 订阅状态 |
| `sdk.plan` | 2 | 套餐目录 |
| `sdk.order` | 10 + `watchPaymentStatus` 扩展 | 订单支付 |
| `sdk.coupon` | 1 | 优惠券 |
| `sdk.ticket` | 6 | 工单 |
| `sdk.invite` | 6 | 邀请佣金 |
| `sdk.notice` | 1 | 公告 |
| `sdk.knowledge` | 2 | 知识库 |
| `sdk.appConfig` | 2 | 站点配置 |
| **合计** | **48 + 1 扩展** | |

门面方法：`initialize` / `login` / `register` / `adoptAccessToken` / `logout` / `dispose`，加 7 个状态 getter。
