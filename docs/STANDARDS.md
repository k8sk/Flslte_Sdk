# flslte_sdk 开发规范

> 本文是 `flslte_sdk` 的唯一工程约束来源。任何提交都必须能对照本文逐条自检。
> 违反规范视为缺陷，与逻辑错误同等处理。

---

## 1. 项目定位

| 项 | 值 |
|---|---|
| 包名 | `flslte_sdk` |
| 主入口 | `FlslteSDK` |
| 支持面板 | `xboard`、`v2board`（仅此两个） |
| 目标宿主 | FlClash（`chen08209/FlClash`）二开 |
| 用途 | 认证、用户信息、订阅状态、套餐、订单、支付、优惠券、邀请、公告、工单 |

SDK 只做**协议适配**，不做 UI、不缓存业务数据、不做代理内核、不做自动续费调度。
远程配置快照由 `ConfigSnapshotStore` 管理；其他本地数据由宿主管理。

---

## 2. 环境与依赖

```yaml
environment:
  sdk: '>=3.10.0 <4.0.0'
  flutter: '>=3.50.0'
```

以上约束与 FlClash `main` 分支保持一致，确保 SDK 可直接被其依赖。

| 依赖 | 版本 | 理由 |
|---|---|---|
| `dio` | `^5.11.1` | 与 FlClash 同版本，避免 adapter 行为差异 |
| `shared_preferences` | `^2.5.6` | Token 持久化，宿主已内置 |
| `flutter_lints` | `^6.0.0` | 与 FlClash 同一 lint 基线 |

### 2.1 禁止引入的依赖

| 依赖 | 原因 |
|---|---|
| `freezed` / `json_serializable` / `build_runner` | 需要代码生成，被二开方 vendor 时极易缺失 `.g.dart`；模型改为手写不可变类 |
| `socks5_proxy` | 代理能力由 `ProxyAdapter` 注入，SDK 不绑定具体实现 |
| `provider` / `riverpod` / `get_it` | 依赖注入由宿主负责，SDK 自身只用构造器注入 |

---

## 3. 分层与依赖方向

```
sdk          ← 门面，唯一持有 Http + Token 生命周期
 ├── panels  ← 面板策略（路径 / 信封 / 认证头风格 / API 实现）
 ├── contracts ← 纯接口，零实现
 └── core    ← 基础设施（config / http / auth / response / error / utils）

models  ← 无依赖，可被以上任意层引用
```

**硬规则**

1. 依赖只能向下：`sdk → panels → contracts → models`，`panels → core`，`core` 不引用 `panels` 与 `contracts`。
2. `models` 可引用 `core/config/constants` 与 `core/utils` 中的**纯常量与纯函数工具**
   （`JsonRead`、`PriceCodec`、`TrafficFormatter`）；不得引用 `core/error`、`core/http`、
   `core/auth`、`core/logging`。模型只做数据转换，不抛 SDK 异常、不做 IO —— 判定失败与否是调用层的职责。
3. `contracts` 只引用 `models`，不引用 `core` / `dio`。文档注释里提到异常类型时写名字，不 import。
4. 面板之间**零交叉引用**：`v2board` 不得 import `xboard` 下任何文件。
5. 除 `lib/flslte_sdk.dart` 外，任何文件不得被外部直接 import。

---

## 4. 命名

| 对象 | 规则 | 示例 |
|---|---|---|
| 包 / 目录 | `snake_case` | `panels/xboard` |
| 文件 | `snake_case.dart`，按领域命名 | `xboard_order_api.dart` |
| 类 / 枚举 / 扩展类型 | `UpperCamelCase` | `FlslteSDK`、`PanelProfile` |
| 抽象契约 | 以 `Api` 结尾 | `AuthApi` |
| 异常 | 以 `Exception` 结尾 | `AuthException` |
| 常量类 | `abstract final class` | `HttpConstants` |
| 私有字段 | `_camelCase` | `_tokenManager` |
| 面板实现类 | `<Panel>` 前缀 | `XboardOrderApi` |
| 布尔 | `is` / `has` / `can` / `enable` 前缀 | `isAuthenticated` |

`panelType` 只接受字符串 `'xboard'` 与 `'v2board'`，大小写不敏感，其余一律抛 `ConfigException`。

---

## 5. 甜品区（代码规模）

| 对象 | 理想 | 硬上限 | 超限处理 |
|---|---|---|---|
| 函数 / 方法 | ≤ 30 行 | 40 行 | 抽纯函数 |
| 类 / 文件 | 80–200 行 | 300 行 | 拆分职责 |
| 单行宽度 | ≤ 100 | — | 换行或抽变量 |
| 控制流嵌套 | ≤ 2 | 3 | early return + 抽方法 |

**超限当轮必须拆，不允许"下轮再拆"。**

---

## 6. 禁止硬编码

业务代码中出现下列字面量视为缺陷：

| 类别 | 归属常量 |
|---|---|
| URL 路径 | `panels/*/<panel>_paths.dart` |
| 请求头名 / MIME / HTTP 状态码 / 超时 / scheme | `HttpConstants` |
| 存储键 | `StorageKeys` |
| 金额 / 流量单位换算 | `MoneyUnit`、`TrafficUnit` |
| 周期、订单状态、订单类型、工单状态、优惠券类型、结账类型、重置方式 | `BusinessConstants` |
| 响应字段名（`status` / `data` / `message` / `total` …） | `ResponseKey` |
| 验证码字段名 | `CaptchaField` |
| 用户可见文案 | `SdkErrorMessages`（可注入覆盖） |
| 包名 / UA / 日志 tag / 语言 | `AppConstants` |

**判定标准**：同一字面量出现 2 次即必须抽取；出现 1 次但语义属于上表类别，同样必须抽取。

唯一允许的内联字面量：`0`、`1`、`''`、`null`、纯数学换算系数之外的比较基准。

---

## 7. HTTP 层规则

1. **单出口**：所有请求经 `HttpClient`，面板 API 不得直接持有 `Dio`。
2. **拦截器只做 3 件事**：注入认证头、日志、响应解码。禁止在拦截器里做业务判断。
3. **认证头风格由面板决定**，不嗅探：
   - `xboard` → `AuthHeaderStyle.bearer`（`Authorization: Bearer <token>`）
   - `v2board` → `AuthHeaderStyle.raw`（`Authorization: <token>`）
   - 禁止 `startsWith('Bearer ')` 之类的补全/剥离逻辑。
4. **公开路径**由 `ApiPaths.publicPaths` 声明，精确匹配，禁止前缀模糊匹配。
5. **错误统一出口**：`DioException` → `ExceptionMapper` → `FlslteException`，业务层只处理 `FlslteException`。
6. **响应统一解析**：`EnvelopeParser` 按面板解析为 `ApiEnvelope`，业务层不读原始 JSON 信封。
7. **重试**：不做自动重试（幂等性无法通用保证），由调用方决定。

---

## 8. 认证与 Token

| 项 | 规则 |
|---|---|
| 令牌来源 | 登录/注册响应的 `auth_data` |
| `token` 字段 | 永远不当作访问令牌（它是订阅令牌） |
| 存储 | `TokenStore`，默认 `PrefsTokenStore`，测试用 `MemoryTokenStore` |
| 状态 | `AuthState.unauthenticated` / `authenticated`，通过 `Stream` 广播 |
| 失效 | 收到 401/403 → 抛 `AuthException`，**不自动清 Token**（由宿主决定是否登出） |
| 生命周期 | `FlslteSDK.dispose()` 负责关闭 Stream 与 Dio |

---

## 9. 数据模型规则

1. 全部手写不可变类：`final` 字段 + `const` 构造 + `factory fromJson`。
2. 缺失字段一律给安全默认值，禁止 `!` 强解包。
3. 金额统一为 **分**（`int`），字段名以 `Cents` 结尾。
4. 流量统一为 **字节**（`int`），套餐容量字段为 **GB**，以 `Gb` 结尾。
5. 时间统一为 `DateTime?`，`null` 表示长期有效（不区分 `0` / `null` / `''`，解析时统一转 `null`）。
6. 面板差异用**参数**表达，不用 `if (panel == ...)`：
   - 例：`Plan.fromJson(json, priceFormat: PriceFormat.yuan)`
7. 不做向后兼容别名（`typedef LoginResult = LoginData` 之类一律禁止）。

---

## 10. 异常体系

```
FlslteException (abstract, message + statusCode)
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

规则：

1. 每个异常必须带**可展示文案**（来自 `SdkErrorMessages`，若服务端返回了 `message` 则优先使用服务端文案）。
2. 禁止 `throw Exception('...')` 与 `throw UnimplementedError()`。
3. 禁止空 `catch`；至少转换为 `FlslteException` 后抛出。
4. `catch (e)` 后 `rethrow` 仅允许在 `on FlslteException` 分支。

---

## 11. 注释规则

- 只写 `///` 公共 API 文档注释，说明**做什么、参数含义、可能抛出的异常**。
- 禁止解释"这行代码在干什么"的注释。
- 禁止保留被注释掉的代码、TODO、FIXME。
- 禁止 `// ignore_for_file:` 批量关闭 lint；确需忽略时用单行 `// ignore: <rule>` 并说明原因。

---

## 12. 提交自检清单

- [ ] 无新增硬编码（第 6 节逐类核对）
- [ ] 所有文件 ≤ 300 行，方法 ≤ 40 行，嵌套 ≤ 3
- [ ] 无跨面板 import
- [ ] 无 `Bearer` 嗅探 / 旧响应结构分支 / `typedef` 兼容别名
- [ ] 新增公共 API 有 `///` 注释
- [ ] 新增常量已归入对应常量类
- [ ] 无 `print`、无 `TODO`、无未使用 import
- [ ] `docs/PROGRESS.md` 已更新状态
