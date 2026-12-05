# 阶段 6 · 完成报告

> 模板：规格书 §15.4
> 日期：2026-12-01

---

```
阶段：6 — Update Manager
完成状态：已完成
```

## 本阶段目标（规格书 §4.6、§12 阶段 6）

1. 版本比较、`minimum_supported_version`、`force_update`；
2. `app_update.json` 解析：版本、version_code、release_notes、各平台下载地址与 SHA-256；
3. 下载后按 SHA-256 与 size 校验；
4. **平台级签名验证**（APK 证书 / Authenticode），且明确「JSON 的 SHA-256 不能代替安装包签名验证」。

## 实际修改

全部为新增，另有一处异常类型追加：

| 文件 | 职责 |
|---|---|
| `lib/src/core/update/app_version.dart` | 点分数字版本比较（含预发布、构建元数据） |
| `lib/src/core/update/app_update_info.dart` | `app_update.json` 模型：`UpdateArtifact` + `AppUpdateInfo` |
| `lib/src/core/update/update_checker.dart` | `UpdateUrgency` 决策：none / optional / forced |
| `lib/src/core/update/package_verifier.dart` | `PackageVerifier` 接口 + `DenyAllPackageVerifier` 默认 |
| `lib/src/core/update/download_manager.dart` | 下载 → SHA-256 → size → 平台签名，任一失败即抛 |
| `lib/src/core/update/update_manager.dart` | 解析文档 / 决策 / 下载 的门面 |
| `lib/src/core/error/flslte_exception.dart` | **修改**：新增 `UpdateException` |
| `lib/flslte_sdk.dart` | 新增 6 条 export |
| `test/core/app_version_test.dart` | 11 例 |
| `test/core/update_checker_test.dart` | 10 例 |
| `test/core/download_manager_test.dart` | 9 例 |

未新增任何依赖：`ConfigFetcher` 复用阶段 5 的注入点，`sha256Hex` 复用阶段 5 的 `crypto`。

## 关键设计决定

1. **平台验证由宿主注入，默认拒绝**。SDK 不捆绑安装器或平台通道；`PackageVerifier` 是接口，默认实现 `DenyAllPackageVerifier` 恒返回 `false`。这样「忘记接线」的后果是**装不上**，而不是「悄悄装了个未验证的包」。
2. **SHA-256 与签名是两道独立检查，都必须过**。manifests 的 sha256 证明「下载完整」，但发布者与签名者同源，无法证明「安装包真实」。规格书 §4.6 末段正是这个意思。
3. **缺 sha256 直接拒绝**，而不是「跳过校验继续下载」——一个残缺的 `app_update.json` 不能降低检查强度。
4. **强制更新有两个独立触发**：低于 `minimum_supported_version`，或发布者置 `force_update`。任一成立即 forced——服务器已不再接受旧客户端时，不能被自己的 `force_update: false` 推翻。
5. **解析失败不抛异常**：畸形文档返回 `null`，`UpdateDecision` 退回 `none`。坏发布不应让 App 启动崩溃，更不应误触强制更新。
6. **不允许降级**：已装版本高于发布版本时决策为 `none`。

## 兼容性影响

纯新增。`UpdateException` 继承自 `FlslteException`，宿主既有的 `on FlslteException` 捕获逻辑自动覆盖它。

## 安全审查

| 检查项 | 结论 |
|---|---|
| 哈希不符 | ✅ 测试：拒绝，且 verifier 未被调用（先于签名检查） |
| 缺 sha256 | ✅ 测试：拒绝 |
| size 不符 | ✅ 测试：拒绝 |
| **哈希正确但签名未通过** | ✅ 测试：仍拒绝（核心要求） |
| **默认验证器** | ✅ 测试：`DenyAllPackageVerifier` 拒绝一切 |
| 平台无对应包 | ✅ 测试：拒绝 |
| 畸形 JSON | ✅ 测试：返回 null，不抛、不强制更新 |
| 降级攻击 | ✅ 测试：已装 2.0 > 发布 1.5 → 不降级 |
| 版本字符串陷阱 | ✅ 测试：`1.10.0 > 1.9.9`（非字典序） |

### 关键行为实测

```
哈希正确的安装包，在默认验证器下：
RESULT: refused -> installer signature not accepted for android
```

## 执行的验证命令与真实结果

```
dart format --output=none --set-exit-if-changed lib test tool
  → Formatted 175 files (0 changed)   [exit 0]

flutter analyze --no-fatal-infos
  → No issues found! (ran in 1.5s)

flutter test --reporter compact
  → 00:07 +342: All tests passed!
```

新增 27 条测试（315 → 342），既有测试无回归。

## 本阶段修复的一个真实缺陷

`AppVersion.hashCode` 最初用原始 `_parts` 计算，导致 `1.2` 与 `1.2.0` **比较相等但哈希不同**——违反 `==`/`hashCode` 契约，会让 `Set`/`Map` 查找失败。测试直接暴露（`Expected: <119524292> Actual: <534542411>`）。改为对「去尾零后的规范形式」取哈希，并补了 `==`/`hashCode` 一致性用例。

## 未执行的验证及原因

| 项 | 原因 |
|---|---|
| 真实 APK / Authenticode 验证 | 需要平台通道与真实安装包；本阶段只定义接口与默认拒绝 |
| 真实下载 | 无发布端；`ConfigFetcher` 由宿主注入，测试用内存映射 |
| 安装动作本身 | 规格书未要求 SDK 执行安装，且安装应归宿主/系统 |

## 已知问题 / 待确认事项

| # | 事项 | 归属 |
|---|---|---|
| 1 | `PackageVerifier` 的具体实现（Android APK 证书、Windows Authenticode）需宿主提供 | 宿主 / 阶段 7 |
| 2 | 断点续传、进度回调未实现 | 可按需追加，非规格书要求 |
| 3 | `version_code` 仅在版本号相等时可作为次要判据，当前未用于决策 | 若面板以 code 为准，可调整 |

## 下一阶段建议

**阶段 7：FlClash 集成与回归**。这是收尾阶段，需要做：

1. 宿主注入 `ApiEndpointResolver`、走代理的 `Dio`、安全 `TokenStore`；
2. 把阶段 5 的 `panels.json` 解析成 `EndpointResolver`（此前遗留的衔接点）；
3. 验证订阅边界：SDK 只给 URL，FlClash 负责下载/解析/导入；
4. 生命周期：`dispose` 不关闭宿主 Dio、精确移除拦截器；
5. 真实故障切换与回归报告。

> 该阶段大部分是**文档 + 示例代码**，真正可自动化的部分会写成集成测试；无法在本机执行的项目（真实面板、真实代理）会在报告中明确列出。
