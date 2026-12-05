# 阶段 4 · 完成报告

> 模板：规格书 §15.4
> 日期：2026-11-30

---

```
阶段：4 — 多面板适配
完成状态：已完成（无需新建适配器；见 §关键结论）
```

## 关键结论：不需要新建 Xiao adapter

用户说明：**Xiao 的面板就是 V2Board 的一个分支，没有改名字。**
源码确认属实——`readme.md` 指向 `github.com/wyx2685/v2board`，`composer.json` 的 `name` 仍是 `v2board/v2board`。

因此「Xiao_V2Board」的契约**就是**本目录 `v2board-master` 的契约，而现有 `V2boardApi` 已按该契约实现。
阶段 0 报告中「Xiao_V2Board 无源码、契约待验证」的阻塞项**已解除**，并已回填到 `docs/phase0/API_CONTRACT_DIFF.md`。

## 本阶段目标与结论对照

| 原计划 | 结论 |
|---|---|
| 按真实契约实现 Xiao_V2Board adapter | **不必要**：契约与 V2Board 相同，复用现有实现 |
| 补齐字段映射 | **已核验全部通过**（见下） |
| 补齐错误码 | 分支统一 `abort(500, …)`，现有 `ExceptionMapper` 已正确处理 |
| 面板类型注册 | 新增 `xiaoV2Board` **别名**（非新枚举值） |

## 实际修改

| 文件 | 类型 | 说明 |
|---|---|---|
| `lib/src/panels/panel_type.dart` | 修改 | `parse` 接受 `xiaoV2Board` 别名 → 解析为 `PanelType.v2board` |
| `test/panels/panel_type_test.dart` | 新增 | 4 例：别名解析、大小写/空白、原值不变、未知仍拒绝 |
| `docs/phase0/API_CONTRACT_DIFF.md` | 修改 | 改写 Xiao_V2Board 身份与取证状态；新增 §0.2 契约核验 |
| `docs/phase0/RETRY_SAFETY.md` | 修改 | 按源码复核重写响应丢失策略（见阶段 3 报告） |

**未新增任何面板 API 类**：分支的客户端路由是上游超集，SDK 已包装的子集全部与本分支一致。

## 字段级核验（源码证据，全部通过）

| SDK 假设 | 源码事实 |
|---|---|
| `getActiveSession` 返回 **map**（GUID 为键） | `$sessions[$guid] = $meta`；`getSessions()` 返回 `(array) Cache::get(...)` |
| 会话键 `ua` / `login_at` | `addSession(..., ['ip'=>…, 'login_at'=>time(), 'ua'=>$request->userAgent(), 'auth_data'=>…])` |
| 订单字段 `refund_amount` | `OrderService`：`$order->refund_amount`、`$order->surplus_amount` |
| XBoard 无 `unbindTelegram`，V2Board 有 | XBoard 全仓 grep 无结果；本分支 `get('/unbindTelegram')` |
| 业务错误走 HTTP 500 | 控制器统一 `abort(500, __('…'))` |
| 认证头为原始 JWT（无 `Bearer`） | 端到端实测：`Authorization: jwt`（非 `Bearer jwt`） |

## 分支独有端点：**未包装**（有意）

本分支 `/api/v1` 客户端路由是上游的超集。以下存在但 SDK 未提供 API：

| 路由 | 方法 | 为何不包装 |
|---|---|---|
| `/user/checkLogin` | GET | 可用现有 `user.getInfo` + 401 判断替代，避免两套登录态语义 |
| `/user/telegram/getBotInfo` | GET | 仅 Telegram 绑定流程需要，当前 SDK 不支持绑定 |
| `/user/knowledge/getCategory` | GET | 知识库分类；`knowledge/fetch` 已返回分组结构 |
| `/user/server/fetch` | GET | 属**节点域**，规格书 §9 明确订阅/节点归 FlClash，SDK 不接管 |
| `/user/redeemgiftcard` | POST | **改状态**；`supportsGiftCard = false` 刻意不暴露，避免宿主误用 |
| `/passport/auth/token2Login` | GET | 免密登录，安全面需单独设计 |
| `/passport/comm/pv` | POST | 访问计数/遥测，与业务无关 |

> `/user/server/fetch` 不包装是**遵循规格书 §9 的职责边界**，不是遗漏。

## 兼容性影响

- 别名是纯新增：`v2board`、`xboard` 的解析结果不变；未知值仍抛 `ConfigException`。
- 端到端实测：`panelType: 'xiaoV2Board'` → `sdk.panelType == 'v2board'`，认证头 `jwt`，信封解析正确。
- 配置文件里写 `xiaoV2Board` 的部署现在能直接初始化，无需改配置。

## 安全审查

- 别名不改变任何线路行为（路径、认证头、信封、退避策略），因此不引入新的安全面。
- 未包装的 `redeemgiftcard` 继续保持不可达，符合 `supportsGiftCard = false` 的原设计。
- 未包装的 `server/fetch` 避免把节点信息拉进面板域，符合规格书职责划分。

## 执行的验证命令与真实结果

```
dart format --output=none --set-exit-if-changed lib test tool
  → Formatted 153 files (0 changed)   [exit 0]

flutter analyze --no-fatal-infos
  → No issues found! (ran in 1.7s)

flutter test --reporter compact
  → 00:06 +285: All tests passed!
```

新增 4 条测试（281 → 285）。

### 端到端实测

```
panelType=v2board email=a@b.c auth=jwt

# 即：initialize(panelType: 'xiaoV2Board') 解析为 v2board，
#     使用原始 JWT 认证头，信封解析正确。
```

### 路由清单复核

```
$ dart run tool/sync_routes.dart --xboard .../Xboard-master --v2board .../v2board-master
wrote test/panels/panel_routes.json: 54 xboard, 50 v2board routes
# 与既有清单逐条比对：新增 0，删除 0
```

## 未执行的验证及原因

| 项 | 原因 |
|---|---|
| 真实面板联调 | 无运行中的面板实例 |
| 分支独有端点的行为 | 未包装，故未测试 |

## 已知问题 / 待确认事项

| # | 事项 | 建议 |
|---|---|---|
| 1 | 是否需要包装 `checkLogin`（轻量登录态探测） | 若宿主希望降低启动期请求量，可加；当前用 `getInfo` 已足够 |
| 2 | 是否支持 Telegram 绑定（`getBotInfo`） | 属产品决策，非技术阻塞 |
| 3 | `getCategory` 是否需要独立 API | `knowledge/fetch` 已含分组，暂不需要 |

## 下一阶段建议

进入**阶段 5：Remote Config 镜像**。可完全离线实现并单测：

1. `BootstrapConfig`（内置镜像根、Ed25519 公钥、最低 schema 版本）；
2. `index.json` 验签（RFC 8785 JCS + Ed25519）、`sha256` 文件校验；
3. 多镜像并行拉取、选最高有效 generation、冲突拒绝；
4. generation 防回滚 + 过期宽限；
5. 原子快照提交（禁止新旧文件混合生效）；
6. 本地缓存与首次启动安全默认值。

> Ed25519 需要新增依赖（如 `cryptography`），阶段 5 开工前会先说明选型与体积影响。
