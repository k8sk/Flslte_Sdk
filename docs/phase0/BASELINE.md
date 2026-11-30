# 阶段 0 · 项目基线报告

> 采集时间：2026-11-30
> 分支：`claude/goofy-cohen-3e857a`（worktree，基线提交 `a2ef539`）
> 依据：《FlClash 二次开发通用 AI 开发任务书与技术规格》§15.1.2、§15.3

本文记录**实际执行**的命令与**真实**输出。未执行的项在第 5 节单独列出，不臆造。

---

## 1. 仓库与环境

| 项 | 实测值 |
|---|---|
| 包名 | `flslte_sdk` v1.0.0（`publish_to: none`） |
| 仓库形态 | 单一 Flutter package，非 monorepo，无 melos / build_runner |
| Git 分支 | `claude/goofy-cohen-3e857a`（基于 `main`） |
| 提交数 | 2（`c858a53` vendor 面板 SDK、`a2ef539` 加固传输隔离） |
| 工作区状态 | clean（无未提交改动） |
| 平台 | Windows 10，bash |
| Flutter | 3.50.0 stable |
| Dart | 3.14.0 |
| CI | `.github/workflows/ci.yml`，`flutter-version: 3.50.1` |

### 1.1 依赖（`pubspec.lock` 实测解析结果）

| 依赖 | 约束 | 解析版本 | 规格书描述 |
|---|---|---|---|
| `dio` | `^5.11.1` | **5.11.1** | ✅ 一致 |
| `shared_preferences` | `^2.5.6` | **2.5.6** | ✅ 一致 |
| `flutter_lints` | `^6.0.0` | **6.0.0** | ✅ 一致 |

`environment: sdk >=3.10.0 <4.0.0`、`flutter >=3.50.0` —— 与规格书一致。

---

## 2. 目录与职责

```
lib/
├── flslte_sdk.dart            公开出口（仅 export src/）
└── src/
    ├── sdk/                   门面 FlslteSDK + SdkModules 装配 + payment_watcher
    ├── core/
    │   ├── auth/              TokenManager / TokenStore / AuthState / 安全等级 / 失败策略
    │   ├── config/            SdkConfig / HttpConfig / LogConfig / 常量（路径·状态码·单位·文案）
    │   ├── http/              HttpClient 单出口 + DioFactory + InterceptorInstaller + 3 拦截器
    │   ├── response/          ApiEnvelope + EnvelopeParser 接口
    │   ├── error/             异常层级 + ExceptionMapper
    │   ├── logging/           SdkLogger
    │   └── utils/             json_read / price_codec / proxy_endpoint / traffic_formatter
    ├── contracts/             11 个纯接口（零实现、零依赖）
    ├── models/                19 个不可变手写模型
    └── panels/
        ├── panel_type.dart    enum { xboard, v2board }   ← 只有两种
        ├── panel_profile.dart 面板策略值对象 + PanelCapabilities
        ├── panel_registry.dart 唯一同时知道两个面板的文件
        ├── xboard/             paths + envelope_parser + profile + 11 个 API
        └── v2board/            同上
```

依赖方向（由 `test/arch/layering_test.dart` 机械强制）：`sdk → panels → contracts → models`、`panels → core`，单向无环。

---

## 3. 基线检查结果（全部实际运行）

```
$ flutter pub get
Changed 61 dependencies!

$ dart format --output=none --set-exit-if-changed lib test tool
Formatted 125 files (0 changed) in 0.24 seconds.        exit=0

$ flutter analyze --no-fatal-infos
No issues found! (ran in 42.8s)

$ flutter test --reporter compact
00:16 +208: All tests passed!
```

| 检查 | 结果 |
|---|---|
| 格式化 | ✅ 0 文件需改动 |
| 静态分析 | ✅ No issues found |
| 测试 | ✅ **208 / 208 通过**（19 个测试文件） |

规格书 §11.3 称“约 19 个 Dart 测试文件、grep 统计 test/testWidgets 调用点约 208 个”——实测吻合（19 文件 / 208 用例）。

### 3.1 测试覆盖分布

| 目录 | 文件数 | 覆盖内容 |
|---|---|---|
| `test/arch/` | 2 | 分层方向、面板隔离；wire 字段/状态码/路径禁止内联 |
| `test/core/` | 7 | 信封解析、json 读取、价格、代理、令牌、异常、文案 |
| `test/sdk/` | 8 | 登录、账号、目录、支付轮询、配置校验、拦截器生命周期、auth 策略 |
| `test/panels/` | 1 | 端点契约（对照 `panel_routes.json`） |

`panel_routes.json` 由 `tool/sync_routes.dart` 从两个面板的 Laravel 路由文件生成，记录 XBoard 29 GET / 25 POST、V2Board 26 GET / 24 POST。

---

## 4. 规格书 §2「代码审查结论」逐条复核

> 结论：**7 条全部在 HEAD 上成立**，其中第 3 条（`startsWith` 前缀误匹配）经实测确认是可利用的缺陷。

| # | 规格书陈述 | 成立 | 证据（HEAD） |
|---|---|---|---|
| 1 | Dart ≥3.10 <4.0，Flutter ≥3.50，Dio 5.11.1，SharedPreferences 2.5.6 | ✅ | `pubspec.yaml` + `pubspec.lock` |
| 2 | PanelType 只有 xboard、v2board；Registry 注册两个 Profile；不能据此认定 Xiao_V2Board 已兼容 | ✅ | `panel_type.dart:5-7` 枚举仅两值；`panel_registry.dart:15-22` |
| 3 | 部分拦截器用 `options.uri.toString().startsWith(origin)` 判断归属，存在前缀误匹配 | ✅ | `auth_interceptor.dart:78`、`body_interceptor.dart:55`、`request_log_interceptor.dart:62` |
| 4 | SdkConfig 单 `baseUrl`；HttpClient 固定 `_baseUrl`，需动态 EndpointResolver | ✅ | `sdk_config.dart:27`、`http_client.dart:46,127` |
| 5 | HttpRequest 缺 RetrySafety / 幂等键元数据，须逐端点审计 POST | ✅ | `http_request.dart` 仅 path/method/query/body；全库无 retry/failover 符号 |
| 6 | 默认 PrefsTokenStore 把 token 放 SharedPreferences | ✅ | `sdk_modules.dart:172` 默认 `PrefsTokenStore`；`token_store.dart:54` |
| 7 | SDK 支持宿主注入 Dio；订阅下载/解析/导入仍归 FlClash | ✅ | `http_config.dart:67` `Dio? dio`；`docs/FLCLASH_INTEGRATION.md` §1 职责表 |

### 4.1 第 3 条的实测验证（`dart run` 原始输出）

`origin = 'https://panel.test'`：

| 请求 URL | `startsWith(origin)` | 期望 | 判定 |
|---|---|---|---|
| `https://panel.test/api/v1/user/info` | true | 命中 | ✅ |
| `https://panel.test.evil.com/...` | **true** | 不命中 | ❌ **令牌外泄** |
| `https://panel.test-marketing.com/x` | **true** | 不命中 | ❌ 误命中 |
| `https://panel.test:8443/...` | **true** | 不命中（端口不同） | ❌ 误命中 |
| `http://panel.test/...` | false | 不命中 | ✅（但靠字符串巧合） |
| `https://PANEL.TEST/...` | **false** | 命中（主机名不区分大小写） | ❌ 漏命中，令牌不附加 |

结论：字符串前缀比较在**子域盗用、后缀相似域名、不同端口**三处可误附加令牌，在**大小写**处会漏附加。必须改为解析 `Uri` 后严格比较 `scheme`+`host`（规范化小写）+`port`。

---

## 5. 未执行的验证及原因

| 项 | 原因 |
|---|---|
| 真实 XBoard / V2Board 面板联调 | 当前环境无面板实例、无凭据 |
| Xiao_V2Board 真实 API 契约 | 本机**无 Xiao_V2Board 源码**（仅 `D:/qq` 下有规格书与一个 FlClash APK）→ 全部标记「待验证」，见 `API_CONTRACT_DIFF.md` |
| 模拟器 / 真机运行 | SDK 为纯 Dart package，无 example 应用 |
| FlClash 宿主集成 | 宿主工程 `chen08209/FlClash` 未在本机检出 |
| `panel_routes.json` 重新生成 | 需要两个面板的后端源码目录，本机没有；沿用已 checked-in 的清单 |

---

## 6. 与规格书的结构性差距（供后续阶段）

| 规格书目标 | 当前状态 | 对应阶段 |
|---|---|---|
| `ApiEndpointResolver` 多地址 | 不存在；`_baseUrl` 为 `final String` | 阶段 1–3 |
| 健康探测 / 断路器 / 故障转移 | 全库无 `retry`/`failover`/`circuit` 符号 | 阶段 2 |
| 请求级 `RetrySafety` | `HttpRequest` 无该字段 | 阶段 2 |
| 动态 base URL | 每请求拼绝对 URL（`http_client.dart:121`），已为改造留出接缝 | 阶段 3 |
| Xiao_V2Board 适配 | `PanelType` 枚举无此值，`panel_type: "xiaoV2Board"` 会被 `parse` 拒绝 | 阶段 4 |
| Remote Config 镜像 | 不存在 | 阶段 5 |
| Update Manager | 不存在 | 阶段 6 |

---

## 7. 对规格书的两处修正建议

1. **§7.2 示例字段名**：规格书写 `final PanelType panelType;`，但现行公开 API 的 `panelType` 是 `String`（`SdkConfig.panelType: String`、`FlslteSDK.initialize(panelType: String)`）。为不破坏旧接入，阶段 3 应保留 `String` 入口，而非改成枚举。
2. **§6 的“GET 通常可标记 safe”需要收紧**：本代码库有 **3 个 GET 会改变服务端状态**（`userResetSecurity`、`inviteSave`、v2board `unbindTelegram`）。分类必须以**端点语义**为准，不能以 HTTP 方法为准。详见 `RETRY_SAFETY.md`。
