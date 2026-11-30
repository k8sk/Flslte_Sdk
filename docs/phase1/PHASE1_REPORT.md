# 阶段 1 · 完成报告

> 模板：规格书 §15.4
> 日期：2026-11-30

---

```
阶段：1 — Endpoint Manager
完成状态：已完成
```

## 本阶段目标

1. 定义 `ApiEndpoint`、`ApiEndpointResolver` 接口与 `EndpointDiagnostics`（规格书 §7.1）；
2. 实现健康状态机、探测、优先级/延迟选择与断路器；
3. 用 mock probe 全量单测，不接入现有 `HttpClient`（接入留待阶段 3）。

## 实际修改

全部为**新增**文件，未改动任何既有 `lib/` 或 `test/` 逻辑：

| 文件 | 行数级别 | 职责 |
|---|---|---|
| `lib/src/core/config/constants/network_constants.dart` | 常量 | 探测超时/间隔、失败/恢复阈值、冷却、EWMA α、并发上限 |
| `lib/src/core/network/endpoint_origin.dart` | 值对象 | scheme+host+port 严格比较，取代 `startsWith` |
| `lib/src/core/network/api_endpoint.dart` | 值对象 | id/clusterId/baseUrl/priority/panelType + `resolve(path)` |
| `lib/src/core/network/endpoint_state.dart` | 枚举 | unknown→checking→healthy/degraded/unhealthy→open→halfOpen |
| `lib/src/core/network/probe_verdict.dart` | 枚举+策略 | 故障分类表（§5.3） |
| `lib/src/core/network/probe_result.dart` | 值对象+typedef | 探测结果 + `HealthProbe` 注入点 |
| `lib/src/core/network/endpoint_health.dart` | 状态机 | 计数、EWMA、阈值、冷却、证书隔离 |
| `lib/src/core/network/endpoint_selector.dart` | 选择器 | 优先级→健康→延迟；粘性；全失效返回 null |
| `lib/src/core/network/concurrency.dart` | 工具 | 并发上限执行器 |
| `lib/src/core/network/endpoint_health_checker.dart` | 探测 | 并发 sweep、超时、冷却跳过、半开试验 |
| `lib/src/core/network/endpoint_diagnostics.dart` | 诊断 | 快照（不含令牌/正文） |
| `lib/src/core/network/api_endpoint_resolver.dart` | 接口 | §7.1 契约 |
| `lib/src/core/network/config_endpoint_resolver.dart` | 实现 | 装配探测/选择/定时器；`recordFailure/recordSuccess` |
| `lib/flslte_sdk.dart` | 出口 | 新增 13 条 export |
| `test/core/endpoint_origin_test.dart` | 测试 | 13 例 |
| `test/core/endpoint_health_test.dart` | 测试 | 9 例 |
| `test/core/endpoint_selector_test.dart` | 测试 | 8 例 |
| `test/core/endpoint_resolver_test.dart` | 测试 | 10 例 |

## 关键设计决定

1. **`EndpointOrigin` 提前就位**：阶段 1 即实现严格 origin 比较，使阶段 3 的拦截器修复有现成依赖，也为 `matches()` 写出“相似域名不命中”的回归测试。
2. **探针通过 `HealthProbe` 函数注入**：`EndpointHealthChecker` 不依赖 Dio/HttpClient，测试可完全离线驱动；阶段 3 只需注入一个真实的只读探测实现。
3. **“先退化、达阈值再切换”**：粘性规则要求当前端点仍健康时保持；一次失败使其 `degraded`，但仍是最高优先级可用节点，故不立即切换——这与规格书 §5.2「主地址达到失败阈值后切换」一致。`forceFailover` 走独立的 `forceOpen` 立即迁走。
4. **`unknown` 可选**：未探测过的端点在首次 sweep 完成前即可用，避免启动期无地址可用。
5. **半开试验**：`open` 冷却结束后探一次，成功才按恢复阈值复归，失败立即重开。

## 兼容性影响

无。未触碰 `SdkConfig`、`HttpClient`、拦截器或既有 API；旧单地址接入完全不变。

## 安全审查

- `EndpointOrigin` 以解析后的 scheme/host（小写）/:port 三元组比较，杜绝前缀误匹配；主机名大小写、显式 `:443` 归一。
- `ConfigEndpointResolver` 在构造时丢弃 `clusterId` 不匹配或 origin 非法的端点，畸形配置不会成为令牌目的地。
- `EndpointDiagnostics` 仅含端点状态，**不含**令牌、请求体或响应体，可安全用于诊断上报。
- 证书探测结果为 `certificateError` 时端点隔离且状态不因阈值放宽——不提供任何绕过 TLS 的路径。

## 执行的验证命令与真实结果

```
dart format --output=none --set-exit-if-changed lib test tool
  → Formatted 142 files (0 changed)   [exit 0]

flutter analyze --no-fatal-infos
  → No issues found! (ran in 1.4s)

flutter test --reporter compact
  → 00:05 +244: All tests passed!
```

阶段 1 新增 36 条测试（208 → 244），全部离线、全部通过；既有 208 条无回归。

## 测试结果

244 / 244 通过。新增用例覆盖规格书 §11.1 中属于阶段 1 的条目：

- **EndpointSelector**：优先级、延迟、粘性、健康状态；
- **HealthChecker**：超时（`ProbeResult` 超时路径）、阈值、并发探测；
- **Failover**：切换成功、全部失效、恢复阈值、抖动抑制（粘性不抖动）；
- **Origin 安全**：相似前缀域名、不同端口、HTTP/HTTPS 差异、大小写。

## 未执行的验证及原因

| 项 | 原因 |
|---|---|
| 真实 HTTP 探测 | 探针实现依赖 HTTP 栈，留待阶段 3 注入；本阶段用 mock probe |
| 真实故障注入（断网/5xx） | 需真实面板或代理，属阶段 2/7 的集成测试 |
| 恢复回切的时间进程 | 冷却基于真实时钟，单测用固定 `DateTime` 覆盖判定逻辑；定时器走 `Timer.periodic` 未做时钟注入 |

## 已知问题 / 待确认事项

| # | 事项 | 归属 |
|---|---|---|
| 1 | 定时器与本阶段未做时钟注入，恢复回切的“真实时间流逝”需集成测试补足 | 阶段 7 |
| 2 | 探针具体请求哪个路径（是否有专用 health 接口）仍待面板取证 | 阶段 2/4 |
| 3 | 集群一致性仍依赖服务端提供可验证的集群身份（见 `API_CONTRACT_DIFF.md` §4） | 阶段 2 |

## 下一阶段建议

进入**阶段 2：Failover 与请求安全**：

1. 定义 `RetrySafety { never, safe, idempotentWithKey }`，按 `docs/phase0/RETRY_SAFETY.md` 的端点清单落到 `ApiPaths` 维度；
2. 实现 `RetryPolicy`（仅 `safe` 重试、指数退避+抖动、总超时预算、跨 endpoint 单次切换）；
3. 把 HTTP 失败分类（`DioException`）映射到 `ProbeVerdict`，接 `recordFailure/recordSuccess`；
4. 加测试强制“每个 `ApiPaths` getter 都有 RetrySafety 分类”，防止新增端点漏标；
5. 集成测试模拟“订单已到达服务端但响应丢失”，断言不自动重放。

> 阶段 2 仍不修改 `HttpClient` 的请求发出口径，只新增策略层与分类器；真正接进 `HttpClient` 留到阶段 3。
