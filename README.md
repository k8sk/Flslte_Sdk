# flslte_sdk

[English](README_EN.md) | **简体中文**

面向 **XBoard** 与 **V2Board** 订阅面板的 Flutter SDK。它把两个面板不一致的
HTTP 接口封装成一套统一的强类型 API，覆盖账号域：认证、用户资料、订阅状态、
套餐、订单、支付、优惠券、邀请返佣、公告、工单与知识库。

主要宿主为 [FlClash](https://github.com/chen08209/FlClash)。依赖包含 `dio`、
`shared_preferences`、`cryptography` 与 `crypto`；无代码生成，模型全部手写。

---

## 特性

- **统一协议** —— 认证头风格、响应信封、价格单位等面板差异在 SDK 内部消化，业务代码不按面板分支
- **能力位声明** —— `sdk.capabilities` 明确每个面板支持的特性；不支持的方法抛 `UnsupportedOperationException` 且不发请求
- **统一错误** —— 所有失败均为 `FlslteException` 子类，携带可展示文案与 HTTP 状态码
- **可注入传输层** —— 复用宿主 Dio 走既有代理链路；拦截器只作用于面板域名，`dispose` 时精确移除
- **令牌安全契约** —— `TokenStore` / `TokenSecurity` 分级，生产环境可注入平台密钥库实现
- **签名远程配置** —— 多个配置镜像按签名与 generation 校验，自动选取多个 API 并故障转移；缓存启动后可热更新

## 安装

```yaml
dependencies:
  flslte_sdk:
    path: ../flslte_sdk
```

环境要求：Dart ≥ 3.10、Flutter ≥ 3.50（与 FlClash main 分支一致）。

## 快速开始

```dart
import 'package:flslte_sdk/flslte_sdk.dart';

final sdk = await FlslteSDK.initialize(
  baseUrl: 'https://panel.example.com',   // 面板根地址，不带 /api
  panelType: 'xboard',                    // 或 'v2board'
  // 生产环境必须注入 keystore 实现的 TokenStore（见接入指南第 6 节）
);

await sdk.appConfig.getPublicConfig();    // 登录页所需的公开配置
await sdk.login(email: email, password: password);
final subscription = await sdk.subscription.getSubscription();
print(subscription.subscribeUrl);

await sdk.dispose();
```

## 关键约定

远程配置的接入、镜像格式、密钥轮换与运行示例见
[远程配置指南](docs/REMOTE_CONFIG.md)。

| 类别 | 约定 |
|---|---|
| 金额 | 整数**分**（字段名以 `Cents` 结尾） |
| 流量 | 整数**字节**；套餐容量为 **GB** |
| 令牌 | `auth_data` 用于 API 认证；`token` 是订阅密钥，不用于认证 |
| 401 / 403 | 抛 `AuthException`；默认不清令牌，可用 `AuthFailurePolicy.clearToken` 改为清除并广播未登录 |
| 令牌存储 | 默认明文（SDK 会打 warning）；生产环境**必须**注入 `TokenStore` |

## 质量保障

- 418 条离线测试，全部通过 mock 传输层运行，无需面板账号
- 分层方向、面板隔离、端点契约与禁止硬编码均由架构测试机械强制
- 每个端点的重试安全性由测试强制（新增端点漏标会失败）
- CI 在每次 push 与 PR 时执行格式检查、静态分析与全量测试

## 已知限制

- 无证书固定，传输安全依赖平台 TLS
- 自动重试**仅限** `safe` 端点；订单、支付、提现等一律不重放
- 面板存在但未封装的端点：`checkLogin`、`telegram/getBotInfo`、`redeemgiftcard`、`gift-card/*`、`server/fetch`
- 令牌默认明文存储，商业客户端必须注入 keystore `TokenStore`
- 安装包平台签名验证（APK 证书 / Authenticode）需宿主实现 `PackageVerifier`；未注入时一律拒绝安装

---

## 文档

| 文档 | 内容 |
|---|---|
| [`docs/INTEGRATION_GUIDE.md`](docs/INTEGRATION_GUIDE.md) | 完整接入指南：安装、参数、令牌、全部模块、模型字段、错误处理 |
| [`docs/FLCLASH_INTEGRATION.md`](docs/FLCLASH_INTEGRATION.md) | FlClash 专项接入：宿主传输层、Riverpod、登录到导入的完整流程 |
| [`docs/STANDARDS.md`](docs/STANDARDS.md) | 工程规范：依赖方向、命名、代码规模、禁止事项 |
| [`docs/README.md`](docs/README.md) | 按角色划分的阅读顺序 |

---

## 许可证

[MIT](LICENSE) © 2026 shgnx7
