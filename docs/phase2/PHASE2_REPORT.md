# 阶段 2 · 完成报告

> 模板：规格书 §15.4
> 日期：2026-11-30

---

```
阶段：2 — Failover 与请求安全
完成状态：已完成（策略与分类层）；失败回放的实际接线在阶段 3
```

## 本阶段目标

1. 定义 `RetrySafety { never, safe, idempotentWithKey }`，逐端点落分类（规格书 §6）；
2. 实现 `RetryPolicy`：仅 `safe` 重试、指数退避 + 抖动、总预算上限（§6 末段）；
3. 把请求失败分类为 `ProbeVerdict` 并接入 resolver 的健康记录（§5.3）；
4. 用测试强制“每个端点都有分类”，新增端点不能漏标（§11.1）。

## 实际修改

| 文件 | 类型 | 说明 |
|---|---|---|
| `lib/src/core/network/retry_safety.dart` | 新增 | 三级枚举；`RetrySafety.unknown = never`（fail closed） |
| `lib/src/core/network/retry_policy.dart` | 新增 | 有界尝试、指数退避+抖动、总预算 |
| `lib/src/core/network/transport_classifier.dart` | 新增 | `FlslteException` → `ProbeVerdict`、`isEndpointFault` |
| `lib/src/panels/path_safety.dart` | 新增 | 按 `ApiPaths` getter 构建的分类表（无 URL 字面量） |
| `lib/src/core/network/config_endpoint_resolver.dart` | 修改 | `recordFailure` 改为接收 `FlslteException` 并按 classifier 记录 |
| `lib/flslte_sdk.dart` | 修改 | 新增 4 条 export |
| `test/core/retry_policy_test.dart` | 新增 | 8 例 |
| `test/core/transport_classifier_test.dart` | 新增 | 7 例 |
| `test/panels/path_safety_test.dart` | 新增 | 6 例（含分类完整性守卫） |
| `test/core/endpoint_resolver_test.dart` | 修改 | `recordFailure` 签名跟进 + 新增“4xx 不影响健康”用例 |

## 关键设计决定

1. **分类按端点、不按方法**：`path_safety.dart` 用 `ApiPaths` getter 作键，`resetSecurity`/`inviteSave`/`unbindTelegram` 三个状态可变 GET 被显式分类，GET 前缀不会被误判为 safe。
2. **未分类即不重试**：`safetyOfPath` 默认 `RetrySafety.unknown`，其 `canRetry == false`。即使守卫测试被绕过，未知端点也不会被自动重放——纵深防御。
3. **分类表用 getter 而非路径字面量**：第一版直接写了 `/api/v1/...` 字符串，被现有架构测试 `no_hardcoded_fields_test.dart`（“api paths are declared only in the path classes”）拦下。改为 `buildPathSafety(ApiPaths)`，既满足架构规则，又让表与端点清单不可能漂移。
4. **`recordFailure` 走 classifier**：4xx/401/403 返回 `neutral` 时不改健康；只有传输故障与 5xx 累计，与健康探测路径共用同一状态机。
5. **`idempotentWithKey` 保留但未启用**：两面板均无幂等键约定（阶段 0 结论），枚举保留给未来服务端能力，当前无任何端点使用。

## 兼容性影响

`ConfigEndpointResolver.recordFailure` 的签名由 `(String, String)` 改为 `(String, FlslteException)`。该方法是阶段 1 新增、尚未被 `lib/` 其他代码调用（仅测试使用），改动无外部影响。

## 安全审查

- **非幂等请求绝不自动重放**：`order/save`、`order/checkout`、`transfer`、`ticket/withdraw`、`newPeriod`、`auth/*`、`changePassword` 全部 `never`。
- **响应丢失的处置**：`RetryPolicy` 只对 `safe` 生效；`never` 端点一律 `canRetry == false`，调用方须用 `order/check`/`order/fetch` 核对（阶段 0 `RETRY_SAFETY.md` §4 的策略）。
- **保险丝**：`maxAttempts`、`maxBackoff`、`totalBudget` 三重上限，且预算在每次重试前检查，避免多层重试叠加。
- 证书错误在 `isEndpointFault` 中为 `false`——换端点不解决证书问题，不触发跨地址重试。

## 执行的验证命令与真实结果

```
dart format --output=none --set-exit-if-changed lib test tool
  → Formatted 148 files (0 changed)   [exit 0]

flutter analyze --no-fatal-infos
  → No issues found! (ran in 1.4s)

flutter test --reporter compact
  → 00:05 +264: All tests passed!
```

新增 21 条测试（244 → 264），既有 244 条无回归。

### 守卫测试有效性验证（人为删除一条分类后）

```
删除 paths.couponCheck 后：
  unclassified paths (add them to path_safety.dart):
    [xboard /api/v1/user/coupon/check, v2board /api/v1/user/coupon/check]
  → Some tests failed.
恢复后：
  → All tests passed.
```

确认守卫会在端点漏标时报错并指出具体路径与面板。

## 未执行的验证及原因

| 项 | 原因 |
|---|---|
| 集成级“订单已到达服务端但响应丢失”注入 | 需真实面板/代理；属阶段 7 的故障注入测试 |
| `RetryPolicy` 接入真实 `HttpClient` | 规格书阶段 3 才改造 HTTP 层，本阶段只建策略与分类 |
| 真实退避时长观测 | 单测固定 `Random` 与毫秒级退避，未做真实时间集成 |

## 已知问题 / 待确认事项

| # | 事项 | 归属 |
|---|---|---|
| 1 | `coupon/check` 是否真的只读（当前按上游语义标 `safe`） | 阶段 2 待实测 / 服务端确认 |
| 2 | 幂等键能力仍待服务端确认，`idempotentWithKey` 暂无使用者 | 服务端 |
| 3 | 跨 endpoint 单次切换策略尚未在 `HttpClient` 实现 | 阶段 3 |

## 下一阶段建议

进入**阶段 3：SDK HTTP 改造**：

1. `HttpClient` 由 `_baseUrl: String` 改为依赖 `ApiEndpointResolver`，按请求解析 base URL（保留旧 `baseUrl` 入口）；
2. 三个拦截器改用 `EndpointOrigin.matches(uri)` 取代 `startsWith`（阶段 1 已备好该类型）；
3. 在 `HttpClient` 内接入 `RetryPolicy` + `TransportClassifier`：只重试 `safe`，失败分类回写 resolver；
4. 明确 `Dio`/拦截器生命周期（现有 `InterceptorInstaller` 已具备）；
5. 加 Origin 前缀攻击的端到端回归（真实请求路径，不只是 `EndpointOrigin` 单测）。

> 阶段 3 会开始改动既有 `HttpClient` 与拦截器，属规格书允许的“保留旧单地址兼容”前提下的必要改造。
