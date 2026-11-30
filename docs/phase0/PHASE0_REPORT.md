# 阶段 0 · 完成报告

> 模板：规格书 §15.4
> 日期：2026-11-30

---

```
阶段：0 — 基线与面板契约确认
完成状态：已完成（XBoard / V2Board 部分）+ 阻塞（Xiao_V2Board 契约缺源码）
```

## 本阶段目标

1. 复核目标分支、依赖、结构、测试、CI、未提交改动；
2. 运行现有测试建立可复现基线；
3. 核对面板真实 API 契约，形成差异表；
4. 形成请求重试安全清单；
5. 报告工程实施风险。

## 实际修改

| 文件 | 类型 | 说明 |
|---|---|---|
| `docs/phase0/BASELINE.md` | 新增 | 基线报告：环境、依赖、检查结果、规格书 7 条结论逐条复核 |
| `docs/phase0/API_CONTRACT_DIFF.md` | 新增 | 面板接口差异表 + Xiao_V2Board 待验证清单 + 健康检查/集群一致性契约 |
| `docs/phase0/RETRY_SAFETY.md` | 新增 | 全端点 RetrySafety 清单 + 3 个危险 GET + 响应丢失处置策略 |
| `docs/phase0/PHASE0_REPORT.md` | 新增 | 本文件 |

**未修改任何 `lib/` 或 `test/` 源码**（阶段 0 纪律：先报告，不提前大规模改代码）。

## 关键设计决定

1. **RetrySafety 按端点语义分类，不按 HTTP 方法**：发现 3 个改变状态的 GET（`userResetSecurity`、`inviteSave`、v2board `unbindTelegram`），若按方法分类会误标为 safe。
2. **不假设 Xiao_V2Board 兼容 V2Board**：无源码，全部标记待验证，阶段 4 前必须取证。
3. **`SdkConfig.panelType` 保持 `String`**：规格书 §7.2 示例用枚举，但现行公开 API 用 `String`，为不破坏 FlClash 接入，阶段 3 保留 `String`。

## 兼容性影响

无。阶段 0 未改代码，现有 208 条测试与公开 API 完全不变。

## 安全审查

- 实测确认 `startsWith(origin)` 会命中 `panel.test.evil.com` 等相似域名 → 令牌外泄风险（阶段 3 修复）。
- 确认 `checkout` 为最高危非幂等请求，禁止任何自动重放。
- 确认默认 `PrefsTokenStore` 明文存储会话令牌，生产需宿主注入 keystore 实现（文档已有要求）。

## 执行的验证命令与真实结果

```
flutter pub get
  → Changed 61 dependencies!

dart format --output=none --set-exit-if-changed lib test tool
  → Formatted 125 files (0 changed)  [exit 0]

flutter analyze --no-fatal-infos
  → No issues found! (ran in 42.8s)

flutter test --reporter compact
  → 00:16 +208: All tests passed!
```

辅助脚本（`/tmp`，临时，不入库）：

- `inspect.dart`：从 `panel_routes.json` 提取各路径 verb → 证实 3 个 GET 改状态。
- `origin.dart`：验证 `startsWith` 对相似域名/端口/大小写的匹配行为 → 证实 §4.1 结论。

## 测试结果

208 / 208 通过；格式化与静态分析均无问题；基线可复现。

## 未执行的验证及原因

| 项 | 原因 |
|---|---|
| 真实面板联调 | 无面板实例、无凭据 |
| Xiao_V2Board 契约 | 本机无源码/文档/抓包 |
| 模拟器/真机 | SDK 无 example 应用 |
| FlClash 宿主集成 | 宿主工程未检出 |
| `panel_routes.json` 重生成 | 无面板后端源码目录 |

## 已知问题 / 待确认事项

| # | 事项 | 依赖方 | 归属阶段 |
|---|---|---|---|
| 1 | Xiao_V2Board 14 项契约证据 | 需源码/抓包 | 阶段 4 前 |
| 2 | 面板是否提供集群身份探测 | 服务端 | 阶段 2 |
| 3 | 面板是否支持幂等键 | 服务端 | 阶段 2 |
| 4 | 是否存在专用健康检查接口 | 面板源码 | 阶段 1 |
| 5 | `coupon/check` 是否真的不核销 | 实测 | 阶段 2 |

## 下一阶段建议

进入**阶段 1：Endpoint Manager**。可完全离线、用 mock endpoint 推进，不依赖第 5 节的阻塞项：

1. 定义 `ApiEndpoint`（id/clusterId/baseUrl/priority/panelType）、`ApiEndpointState` 枚举、`EndpointDiagnostics`；
2. 定义 `ApiEndpointResolver` 接口（`current`/`currentStream`/`initialize`/`refreshHealth`/`forceFailover`/`diagnostics`/`dispose`）；
3. 实现 `EndpointHealthChecker`（可注入探测函数，便于 mock）、`EndpointSelector`（优先级 + EWMA + 粘性）、`CircuitBreaker`（failure/recovery threshold）；
4. 全部配单元测试，不接入现有 `HttpClient`（接入留到阶段 3）；
5. 验证：`flutter analyze` + `flutter test` 全绿，旧 208 条不受影响。

> 阶段 1 **不修改** `SdkConfig`/`HttpClient`，新增代码只落在新目录 `lib/src/core/network/`，与规格书 §7.3 目录一致。
