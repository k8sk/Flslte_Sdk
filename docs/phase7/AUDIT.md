# 阶段 7 后审计报告

> 日期：2026-12-01
> 范围：阶段 1–7 全部新增与修改代码，以及文档
> 方法：静态普查 + 构造探针实际运行验证，不靠阅读推断

---

## 结论摘要

审计发现 **3 个真实缺陷**，均已修复并补回归测试；**1 处文档错误**；**1 处死代码**。

| # | 严重度 | 问题 | 状态 |
|---|---|---|---|
| 1 | **高（安全）** | 空授权源被当作「全部放行」，吞掉宿主 Dio 的凭据 | 已修复 + 测试 |
| 2 | 中 | 一次重试请求被记为多次端点故障，会提前触发熔断 | 已修复 + 测试 |
| 3 | 中 | `neutral` 探测结果会让端点永久卡在 `checking` | 已修复 + 测试 |
| 4 | 低 | README 声称「无自动重试」，与实现相反 | 已修复 |
| 5 | 低 | `ConfigEndpointResolver.recordSuccess` 无调用方 | 已删除 |

审计后：**363 条测试全绿，格式化与静态分析干净。**

---

## 缺陷 1：空授权源导致宿主凭据被吞（高危）

### 位置

`lib/src/sdk/sdk_modules.dart` 的 `_originsOf`

### 原逻辑

```dart
return origins.isEmpty ? null : origins;   // ← 错误
```

`SdkInterceptor.belongs()` 把 `origins == null` 解释为「对每个请求生效」。于是当 resolver 未授权任何源时，拦截器反而作用于**所有**请求。

### 影响

宿主复用自己的 `Dio` 时（`HttpConfig(dio:)` 是推荐接法），`AuthInterceptor._applyToken` 对每个不属于任何面板的请求执行：

```dart
if (token == null || _isPublic(options)) {
  options.headers.remove(HttpHeaderAuthorization);   // 删掉宿主的凭据
}
```

即：**宿主发往任意第三方域名的请求，其 `Authorization` 头被静默删除**。这不是令牌外泄，而是更隐蔽的功能性破坏——宿主自己的 API 调用会莫名其妙 401，且极难定位。

### 探针（修复前实际输出）

```
AUDIT-B: host auth seen after SDK interceptors = null
```

### 修复

返回空集合而非 `null`：

```dart
static Set<EndpointOrigin> _originsOf(ApiEndpointResolver resolver) { … }
```

空集合 = 「不匹配任何 origin」= 拦截器不做任何事，正是「未授权任何源」应有的语义。

### 回归测试

`test/sdk/origin_authorisation_test.dart`：
- 空 resolver → 宿主凭据保留；
- 正常 resolver → 宿主对第三方请求的凭据同样保留。

---

## 缺陷 2：重试导致端点故障重复计数

### 位置

`lib/src/core/http/http_client.dart` 的 `_attemptOnce`

### 原逻辑

每次尝试失败都立即调用 `reporter`。`RetryPolicy` 对 `safe` 端点最多试 3 次。

### 探针（修复前实际输出）

```
AUDIT-A: http attempts=2 recorded=2 [a:503, a:503]
```

### 影响

一次用户动作（如刷新用户信息）在服务端连续 503 时，会被记为 2–3 次端点故障。而熔断阈值是 3。也就是说**一次请求就可能把端点打到 `open`**，比设计的「3 次独立失败」激进得多。

### 修复

把上报移到 `_sendRaw` 的 `finally`，只上报**最后一次**失败的端点与错误：

```dart
try {
  return await retryPolicy.run(…);
} finally {
  if (endpointId != null && error != null) reporter?.call(endpointId, error);
}
```

### 回归测试

`test/core/retry_reporting_test.dart`：
- 可重试的 503 → 多次 HTTP 尝试，但**恰好一次**上报；
- 不可重试的 POST → 一次尝试、一次上报；
- 成功请求 → 零上报；
- 重试会重新读取 resolver，确实可能落到另一个端点。

> 附带确认：跨端点重试本身工作正常（`AUDIT-C: attempts=2 lastHost=https://b.test`），不是缺陷。

---

## 缺陷 3：`neutral` 探测结果让端点卡在 `checking`

### 位置

`lib/src/core/network/endpoint_health.dart` 的 `observe`

### 原逻辑

```dart
case ProbeVerdict.neutral:
  break;      // 保持原状态
```

而 `EndpointHealthChecker._probeOne` 在探测前把状态置为 `checking`。若探针返回 `neutral`（例如探测路径要求认证、返回 401 → `ProbePolicy` 判为 neutral），状态就永远停在 `checking`。

### 探针（修复前实际输出）

```
AUDIT-D: state=checking selectable=true
```

### 影响

不致命（`checking` 仍可选），但：
- 排序上永远劣于 `healthy`，一个健康的端点会被降级排序；
- 诊断面板报告一个从未收敛的状态，误导排障。

### 修复

`neutral` 时若处于 `checking`/`unknown`，收敛为 `healthy`；已稳定的状态不受影响。

### 回归测试

`test/core/endpoint_health_test.dart` 新增「a neutral result never strands an endpoint in checking」。

---

## 缺陷 4：README 与实现相反

`README.md` / `README_EN.md` 的「已知限制」写着：

> 无自动重试与请求去重，幂等性由调用方决定

但阶段 2–3 已实现 `RetryPolicy` 与 `RetrySafety` 分类。已改为准确描述：

> 自动重试**仅限** `safe` 端点；订单、支付、提现等一律不重放

同时更新了测试数量（208 → 363）与代码结构速览（补充 `network/`、`remote_config/`、`update/`、`path_safety.dart`，异常类 9 → 10）。

---

## 缺陷 5：死代码

`ConfigEndpointResolver.recordSuccess` 全库无调用方（HTTP 层只上报失败）。已删除，避免留下「看起来可用的 API」。

---

## 已检查但**未发现**问题的项

| 检查项 | 结论 |
|---|---|
| `panels.json` 授权空集是否被当全放行 | 返回 `null` resolver，调用方必须显式处理 ✅ |
| 配置签名失败是否会漏到 resolver | 端到端测试证明不可达 ✅ |
| 同 generation 内容冲突 | 拒绝且不提交 ✅ |
| 防回滚 | 合法签名的低 generation 被拒 ✅ |
| 原子提交 | 单值写入，`upToDate` 分支正确从存储恢复 ✅ |
| 非幂等请求被重放 | `order/save`、`checkout`、`transfer`、`withdraw`、`newPeriod` 均 `never` ✅ |
| 哈希正确但签名失败是否被安装 | 默认拒绝 ✅ |
| `AppVersion` 的 `==`/`hashCode` 一致性 | 已修并对尾零归一 ✅ |
| 宿主 Dio 生命周期 | `dispose` 不关闭宿主 Dio ✅（既有测试） |
| 拦截器重复安装 | 按 origin 集合重叠去重 ✅ |
| 版本字符串陷阱 | `1.10.0 > 1.9.9` 有测试 ✅ |

---

## 遗留说明

审计只覆盖**可静态与离线验证**的部分。以下无法在本次审计中排除，仍依赖真实环境（已在 `PHASE7_REPORT.md` §5 列出）：真实 FlClash 宿主集成、真实面板联调、真实代理下的故障切换、平台安装包签名校验、非 Windows 平台行为。
