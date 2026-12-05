# 阶段 5 · 完成报告

> 模板：规格书 §15.4
> 日期：2026-12-01

---

```
阶段：5 — Remote Config 镜像
完成状态：已完成
```

## 本阶段目标（规格书 §4、§12 阶段 5）

1. `BootstrapConfig`：内置镜像入口与 Ed25519 公钥（§4.2）；
2. `index.json` 验签：RFC 8785 JCS 规范化 + Ed25519（§4.3）；
3. 多镜像并行拉取，只接受签名有效、选最高有效 generation（§4.4）；
4. 同一 generation 内容冲突即拒绝（§4.4）；
5. generation 单调递增防回滚 + 过期宽限（§4.4）；
6. 每个文件按 SHA-256 校验（§4.3）；
7. required 文件全部通过后**原子提交**（§4.4）。

## 新增依赖（已说明影响）

| 依赖 | 版本 | 原因 |
|---|---|---|
| `cryptography` | ^2.9.0 | 纯 Dart Ed25519。**无新增传递依赖**（`pub add --dry-run` 确认只加 1 个包） |
| `crypto` | ^3.0.8 | SHA-256。此前已是传递依赖，本阶段提升为直接依赖 |

未选择自研 Ed25519：签名算法一旦写错不会报错，只会默默拒绝合法配置或接受伪造配置，风险高于一个 2.9k 行的成熟实现。
该包在 Dart VM 上为纯 Dart，无需平台插件；`flutter pub add` 未引入任何原生配置。

## 实际修改

全部为**新增**文件，未改动既有 HTTP/面板代码：

| 文件 | 职责 |
|---|---|
| `lib/src/core/remote_config/bootstrap_config.dart` | 编译期镜像根 + 公钥 + schema 上限 |
| `lib/src/core/remote_config/jcs.dart` | RFC 8785 规范化（键排序、数字、指数展开） |
| `lib/src/core/remote_config/config_manifest.dart` | `index.json` 解析，`signedBytes` 去签名字段 |
| `lib/src/core/remote_config/config_signature.dart` | `ConfigTrustStore` + Ed25519 验签 + `sha256Hex` |
| `lib/src/core/remote_config/config_fetcher.dart` | 字节获取注入点（不依赖传输层） |
| `lib/src/core/remote_config/config_mirror.dart` | 单个镜像根 |
| `lib/src/core/remote_config/config_snapshot.dart` | 快照编解码 + 原子提交存储接口 |
| `lib/src/core/remote_config/config_validator.dart` | 验签→过期→schema→防回滚→哈希 |
| `lib/src/core/remote_config/remote_config_manager.dart` | 多镜像并行、选最高、冲突拒绝、提交 |
| `lib/flslte_sdk.dart` | 新增 9 条 export |
| `test/support/config_fixture.dart` | 真实 Ed25519 签名 fixture |
| `test/core/config_signature_test.dart` | 15 例：JCS 向量 + 验签全套 |
| `test/core/remote_config_manager_test.dart` | 15 例：选源/回滚/冲突/篡改/过期/原子提交 |

## 关键设计决定

1. **验签最先**：`ConfigValidator.validate` 的顺序是签名 → 过期 → schema → 防回滚 → 哈希。签名不过，后面一律不信任，杜绝“部分接受”。
2. **原子提交靠单值存储**：整个快照编码成**一个 JSON 值**再写入，因此提交是一次写操作。崩溃时要么旧快照完整、要么新快照完整，不存在新旧混合。`MemorySnapshotStore.commit` 先写 staging 再提升，模拟原子改名。
3. **generation 冲突即拒绝**：同一 generation 若两个镜像内容哈希不同，返回 `RefreshOutcome.conflict` 且**不提交**，而不是“先到先得”。
4. **过期宽限不放松校验**：宽限期内仍执行签名、schema、generation 检查，只有 `expires_at` 放松（§4.4 明确要求）。
5. **失败即回退**：所有镜像不可用时返回 `unavailable`，保留上一次已提交快照（`restoreCached`）。
6. **注入 fetcher 而非绑定 Dio**：`ConfigFetcher` 是函数类型，测试完全离线；阶段 7 集成时注入走代理的 Dio。

## 兼容性影响

纯新增模块，不触碰 `HttpClient`、`SdkConfig`、面板 API。旧接入零影响。

## 安全审查

| 检查项 | 结论 |
|---|---|
| 篡改正文 | ✅ 测试：签名后改 `generation` → 拒绝 |
| 未知签名密钥 | ✅ 测试：他人密钥签的清单 → 拒绝 |
| 未知 `key_id` | ✅ 测试：即使信任库有其他密钥 → 拒绝 |
| 缺失签名 | ✅ 测试：无 `signature` → 拒绝 |
| 非 Ed25519 算法 | ✅ 测试：`RSA-SHA256` → 拒绝 |
| 文件哈希不符 | ✅ 测试：改 `panels.json` 字节 → 拒绝 |
| 缺失 required 文件 | ✅ 测试：整个快照不提交 |
| 回滚攻击 | ✅ 测试：合法签名的低 generation → 拒绝且不改已接受值 |
| 镜像内容不一致 | ✅ 测试：同 generation 不同内容 → `conflict`，不提交 |
| schema 过新 | ✅ 测试：拒绝，不半应用未知字段 |
| 私钥不入客户端 | ✅ 设计：`BootstrapConfig` 只含公钥；签名只在测试 fixture 内产生 |
| 密钥轮换 | ✅ 测试：新 key_id 验签通过，同时旧密钥仍可信 |

## 执行的验证命令与真实结果

```
dart format --output=none --set-exit-if-changed lib test tool
  → Formatted 166 files (0 changed)   [exit 0]

flutter analyze --no-fatal-infos
  → No issues found! (ran in 1.4s)

flutter test --reporter compact
  → 00:07 +315: All tests passed!
```

新增 30 条测试（285 → 315），既有测试无回归。

### 关键性质验证

**RFC 8785 规范化（参考向量）**
```
{"b":2,"a":1,"é":3,"A":4}  → {"A":4,"a":1,"b":2,"é":3}   （UTF-16 码元排序）
1000 → 1000    100.0 → 100    -0.0 → 0
1.5e-7 → 0.00000015          1e21 → 1000000000000000000000
```

**键序不影响验签**（JCS 存在的意义）
```
canonical len=225
verify reordered=true
```

## 未执行的验证及原因

| 项 | 原因 |
|---|---|
| 真实镜像拉取 | 无发布端；`ConfigFetcher` 由宿主注入，测试用内存映射 |
| 真实持久化存储 | `MemorySnapshotStore` 用于测试；宿主应实现 `ConfigSnapshotStore`（如写文件/SharedPreferences） |
| `panels.json` 接入端点管理 | 阶段 5 只负责“安全地拿到配置”；把它解析成 `ApiEndpoint` 留给集成层 |

## 已知问题 / 待确认事项

| # | 事项 | 建议归属 |
|---|---|---|
| 1 | `panels.json` → `ApiEndpointResolver` 的解析器尚未实现 | 可作为阶段 5 的后续小任务，或并入阶段 7 |
| 2 | 发布端签名工具（生成 JCS + Ed25519）不在本次范围 | 需发布端提供，或另写一个 `tool/` 脚本 |
| 3 | 镜像 URL 是否需要走面板 failover（`ConfigMirror.endpoint` 已预留字段） | 阶段 7 |

## 下一阶段建议

**阶段 6：Update Manager**。与阶段 5 同构且可离线测试：

1. 版本比较与 `minimum_supported_version` / `force_update`；
2. `app_update.json` 的下载地址与 SHA-256；
3. 平台级验证：Android APK 签名证书、Windows Authenticode；
4. 明确“JSON 里的 SHA-256 **不能**替代安装包签名验证”（§4.6 末段）。

> 需确认：平台级签名校验通常依赖宿主或平台通道（`package_info`/`installer`），SDK 应定义**验证接口**由宿主注入，而非捆绑安装器实现。
