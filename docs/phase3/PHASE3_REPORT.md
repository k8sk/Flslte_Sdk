# 阶段 3 · 完成报告

> 模板：规格书 §15.4
> 日期：2026-11-30

---

```
阶段：3 — SDK HTTP 改造
完成状态：已完成
```

## 本阶段目标

1. `HttpClient` 由固定 `_baseUrl` 改为依赖 `ApiEndpointResolver`，按请求解析地址，保留旧 `baseUrl` 入口（§7.2）；
2. 三处 `startsWith(origin)` 改为严格 scheme+host+port 比较（§8）；
3. 在发送路径接入 `RetryPolicy` + `TransportClassifier`（§6）；
4. 明确 `Dio`/拦截器生命周期（§9）。

## 实际修改

| 文件 | 类型 | 说明 |
|---|---|---|
| `lib/src/core/http/http_client.dart` | **重写** | resolver 解析地址、retry 包装、失败上报钩子 |
| `lib/src/core/http/http_request.dart` | 修改 | 新增 `retrySafety` 字段 |
| `lib/src/core/http/interceptors/sdk_interceptor.dart` | 重写 | `origin: String?` → `origins: Set<EndpointOrigin>?` + `belongs()` |
| `lib/src/core/http/interceptors/auth_interceptor.dart` | 修改 | 严格 origin 匹配 |
| `lib/src/core/http/interceptors/body_interceptor.dart` | 修改 | 严格 origin 匹配 |
| `lib/src/core/http/interceptors/request_log_interceptor.dart` | 修改 | 严格 origin 匹配 |
| `lib/src/core/http/interceptor_installer.dart` | 修改 | 按 origin 集合重叠判定替换陈旧拦截器 |
| `lib/src/core/network/api_endpoint_resolver.dart` | 修改 | 新增 `knownEndpoints` |
| `lib/src/core/network/fixed_endpoint_resolver.dart` | 新增 | 单地址兼容实现 |
| `lib/src/core/network/config_endpoint_resolver.dart` | 修改 | `knownEndpoints`；修复 degraded 计数缺陷 |
| `lib/src/core/network/endpoint_health.dart` | 修改 | **缺陷修复**：`degraded` 不再走成功路径 |
| `lib/src/core/network/transport_classifier.dart` | 修改 | 只把 502/503/504 判为端点故障 |
| `lib/src/core/config/constants/http_constants.dart` | 修改 | 新增 502/503/504 常量 |
| `lib/src/panels/panel_context.dart` | 修改 | 每个请求带 `retrySafety` |
| `lib/src/sdk/sdk_modules.dart` | 修改 | resolver 装配、origin 集合、失败上报 |
| `lib/src/sdk/flslte_sdk.dart` | 修改 | `endpointResolver` 参数 + `endpointDiagnostics()` |
| `test/core/transport_classifier_test.dart` | 修改 | 区分 500 与 502/503/504 |
| `test/core/endpoint_health_test.dart` | 修改 | degraded 计数回归用例 |
| `test/sdk/http_endpoint_test.dart` | 新增 | 11 例：origin 攻击、地址切换、重试 |
| `test/sdk/legacy_entry_test.dart` | 新增 | 单 `baseUrl` 兼容回归 |
| `test/sdk/failover_integration_test.dart` | 新增 | 2 例：503 触发切换、4xx 不影响健康 |
| `test/support/sdk_harness.dart` | 修改 | 支持注入 resolver |

## 关键设计决定

1. **单一地址也走 resolver**：`baseUrl` 被包装成 `FixedEndpointResolver`，`HttpClient` 只有一条代码路径。旧的 `FlslteSDK.initialize(baseUrl: ...)` 完全不变。
2. **拦截器持有 origin 集合而非单个 origin**：集群可能有多地址，每个都要单独授权。`SdkInterceptor.belongs()` 是唯一的匹配入口，杜绝再出现字符串前缀判断。
3. **`knownEndpoints` 进接口**：这是本阶段最重要的安全发现——见下节。一个 resolver 若能在拦截器不知情的情况下切到新域名，令牌就会跟着走。要求 resolver 声明其整个集群，SDK 只对声明过的 origin 附加令牌。
4. **重试与分类分离**：`RetryPolicy` 决定「要不要重试」，`TransportClassifier` 决定「该不该换端点」。两者都只看 `RetrySafety` 与端点语义。

## 本阶段发现并修复的两个真实缺陷

### 缺陷 1：`TransportClassifier` 把所有 5xx 都当成端点故障

第一版沿用 `ProbePolicy`（任何 5xx → degraded），于是 v2board 用一个 **HTTP 500 承载业务错误**（如优惠券无效）时会被重试并计为端点故障。既有测试 5 例失败暴露了它。

修复：只有规格书 §5.3 点名的 **502/503/504** 判为网关故障；普通 500 与业务错误一律 `neutral`。这符合两面板「业务错误用 500」的实际约定（`docs/FLCLASH_INTEGRATION.md` 已注明不要按状态码分类）。

### 缺陷 2：`EndpointHealth` 的 degraded 计数被重置（阶段 1 遗留，阶段 2 未覆盖）

`observe(ProbeVerdict.degraded)` 先调用 `_succeed()`（它把 `consecutiveFailures` 清零）再置为 degraded。结果是：**一个持续返回 5xx 的端点永远不会到达失败阈值，永远不会被切走**。

阶段 2 的测试只跑了 `transportFault`，所以没暴露。本阶段用真实 503 驱动 resolver 时发现。

修复：`degraded` 走 `_fail()` 累计失败；只有当节点尚未 `open` 时才把状态呈现为 `degraded`。已补回归用例。

## 兼容性影响

- **公开 API 仅新增**：`FlslteSDK.initialize(endpointResolver: ...)` 与 `endpointDiagnostics()` 都是新参数/新方法，旧的调用方式不受影响。
- `ApiEndpointResolver` 接口新增 `knownEndpoints`。该接口是本项目自定义抽象，无外部实现者（规格书起草时 app 端尚未集成），故不视为破坏性变更。
- `SdkInterceptor.origin` 改为 `origins`，属 `lib/src` 内部类型，不在公开出口中。
- `legacy_entry_test.dart` 证明：只传 `baseUrl` 的旧接入路径行为不变。

## 安全审查

| 检查项 | 结论 |
|---|---|
| 前缀误匹配 | ✅ 已移除。`grep` 确认 `lib/src/core/http/` 内无 `uri.toString().startsWith(origin)` |
| 令牌发往未授权 origin | ✅ 新增测试：`panel.test.evil.com`、`:8443` 均收不到令牌 |
| resolver 私自切换域名 | ✅ `knownEndpoints` 声明机制 + 测试「未声明 origin 收不到令牌且不解析响应」 |
| 非幂等请求重放 | ✅ `order/save`、`order/checkout` 测试确认只发一次 |
| 业务 500 被当作故障 | ✅ 修复，测试覆盖 |
| TLS | 未改动证书校验；`CertificateException` 在 classifier 中归为 `certificateError`，不触发重试 |
| 日志脱敏 | `RequestLogInterceptor` 只记 path，不记 query/host |

## 执行的验证命令与真实结果

```
dart format --output=none --set-exit-if-changed lib test tool
  → Formatted 152 files (0 changed)   [exit 0]

flutter analyze --no-fatal-infos
  → No issues found! (ran in 1.4s)

flutter test --reporter compact
  → 00:06 +281: All tests passed!
```

新增 15 条测试（266 → 281），既有测试无回归。

### 额外的行为验证

```
# 真实 resolver 在 3 次 503 后切换
current=backup primary=EndpointState.open

# 旧单地址入口
legacy currentId=fixed usable=true baseUrl=https://panel.test

# 前缀攻击
https://panel.test.evil.com  → 无 Authorization 头
https://panel.test:8443      → 无 Authorization 头
https://panel.test           → Bearer <token>
```

## 未执行的验证及原因

| 项 | 原因 |
|---|---|
| 真实面板切换 | 无面板实例 |
| 探针的真实 HTTP 实现 | `HealthProbe` 仍为注入点；真实探测需要面板健康路径（阶段 0 标记待验证） |
| 时钟驱动的定时探测 | 单测固定 `DateTime`，`Timer.periodic` 未做时间注入 |

## 已知问题 / 待确认事项

| # | 事项 | 归属 |
|---|---|---|
| 1 | 真实健康探测路径仍未确定（是否有专用 health 接口） | 阶段 4 / 服务端 |
| 2 | 集群一致性仍需服务端提供可验证身份 | 服务端 |
| 3 | `ConfigEndpointResolver` 的 `recordSuccess` 尚无调用方（HTTP 层目前只上报失败） | 阶段 7 可补 |

## 下一阶段建议

按规格书顺序进入**阶段 4：多面板适配**。但该阶段被阶段 0 的阻塞项卡住：

- **Xiao_V2Board 无源码/文档/抓包**，14 项契约待验证；
- 无证据就新建适配器违反规格书 §15.1.3 与 §13「不得臆造服务端接口」。

建议二选一：
1. 若你能提供 Xiao_V2Board 的后端源码或一组真实请求/响应，我按 `tool/sync_routes.dart` 的模式补路由清单并实现适配器；
2. 若暂时拿不到，则**跳过阶段 4**，先做**阶段 5：Remote Config 镜像**（可完全离线，签名/哈希/防回滚/原子快照都能单测），把阶段 4 留到取证之后。
