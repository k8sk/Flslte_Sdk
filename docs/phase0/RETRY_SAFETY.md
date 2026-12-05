# 阶段 0 · 请求重试安全清单（RetrySafety Inventory）

> 依据：规格书 §6、§15.1.3
> 基线：`a2ef539`。本清单覆盖 SDK 目前能发出的**全部**业务请求（两面板 × 11 个 API 契约）。
> 交叉验证来源：① `lib/src/panels/*/apis/*.dart` 调用点；② `test/panels/panel_routes.json` 记录的每个路径的 HTTP 方法。

---

## 1. 结论摘要

| 项目 | 值 |
|---|---|
| 业务端点总数（去重路径） | 39（两面板并集，`ApiPaths` 全部 getter） |
| 纯读（`safe`） | 25 |
| 状态可变但天然幂等（`safe`） | 4 |
| **禁止自动重试（`never`）** | **10** |
| 可用幂等键（`idempotentWithKey`） | **0**（两面板均未提供幂等键，待服务端确认） |
| **会改变状态的 GET** | **3** ⚠️ 见 §3 |

> **核心纪律**：`RetrySafety` 由**端点语义**决定，**不由 HTTP 方法决定**。GET 不等于安全。

---

## 2. 完整清单

图例：🔴 `never` ｜ 🟢 `safe` ｜ 🟡 `safe`（幂等写）

### 2.1 认证（passport）

| 路径 | 方法 | SDK 方法 | RetrySafety | 跨 endpoint 重试 | 理由 |
|---|---|---|---|---|---|
| `/passport/auth/login` | POST | `auth.login` | 🔴 never | 否 | 每次成功都签发新会话/令牌；响应丢失后重放会多开一个会话 |
| `/passport/auth/register` | POST | `auth.register` | 🔴 never | 否 | 重复注册会产生重复账号或改写到已有账号状态 |
| `/passport/comm/sendEmailVerify` | POST | `auth.sendEmailVerifyCode` | 🔴 never | 否 | 触发发信；重放造成邮件轰炸并消耗发送配额 |
| `/passport/auth/forget` | POST | `auth.resetPassword` | 🔴 never | 否 | 邮箱验证码一次性；响应丢失后重放必然失败，且密码可能已被改 |
| `/passport/auth/getQuickLoginUrl` | POST | `auth.createQuickLoginUrl` | 🔴 never | 否 | 每调用一次生成一个新的免登录 URL |
| `/guest/comm/config` | GET | `appConfig.getPublicConfig` | 🟢 safe | 是 | 纯读站点配置 |

### 2.2 用户（user）

| 路径 | 方法 | SDK 方法 | RetrySafety | 跨 endpoint 重试 | 理由 |
|---|---|---|---|---|---|
| `/user/info` | GET | `user.getInfo` / `validateToken` | 🟢 safe | 是 | 纯读 |
| `/user/getStat` | GET | `user.getStat` | 🟢 safe | 是 | 纯读 |
| `/user/getSubscribe` | GET | `subscription.getSubscription` / `getSubscribeUrl` | 🟢 safe | 是 | 纯读（返回订阅 URL，FlClash 负责后续下载） |
| `/user/update` | POST | `user.updatePreferences` | 🟡 safe | 是 | 写入绝对值（提醒开关、自动续费等），重复写结果相同 |
| `/user/changePassword` | POST | `user.changePassword` | 🔴 never | 否 | 旧密码在首次成功后失效，重放必然失败且造成用户误判；交用户手动重试 |
| **`/user/resetSecurity`** | **GET** | `user.resetSubscriptionToken` | 🔴 never | 否 | **GET 但改状态**：每次调用重新生成订阅令牌并使旧令牌失效，重放会让用户手里的订阅 URL 连环作废 |
| `/user/getActiveSession` | GET | `user.getSessions` | 🟢 safe | 是 | 纯读 |
| `/user/removeActiveSession` | POST | `user.removeSession` | 🟡 safe | 是 | 删除指定会话，重复删除无额外副作用 |
| `/user/transfer` | POST | `user.transferCommissionToBalance` / `invite.transferToBalance` | 🔴 never | 否 | **资金转移**；响应丢失后重放会重复转入余额 |
| `/user/unbindTelegram`（仅 v2board） | **GET** | `user.unbindTelegram` | 🟡 safe | 是 | **GET 但改状态**：解绑是一次性终态，重复解绑无额外副作用，故仍可重试（但仍需 §3 的幂等确认） |
| `/user/comm/config` | GET | `appConfig.getUserConfig` | 🟢 safe | 是 | 纯读 |
| `/user/stat/getTrafficLog` | GET | `subscription.getTrafficLog` | 🟢 safe | 是 | 纯读 |

### 2.3 套餐 / 订单 / 支付（plan / order）

| 路径 | 方法 | SDK 方法 | RetrySafety | 跨 endpoint 重试 | 理由 |
|---|---|---|---|---|---|
| `/user/plan/fetch` | GET | `plan.getPlans` / `getPlan` | 🟢 safe | 是 | 纯读 |
| `/user/order/fetch` | GET | `order.getOrders` | 🟢 safe | 是 | 纯读 |
| `/user/order/detail` | GET | `order.getOrder` | 🟢 safe | 是 | 纯读 |
| **`/user/order/save`** | POST | `order.createOrder` / `createDepositOrder` | 🔴 never | 否 | **创建订单**；响应丢失后重放会产生重复订单/重复充值单 |
| **`/user/order/checkout`** | POST | `order.checkout` | 🔴 **never（最高危）** | 否 | **发起支付**；响应丢失后重放可能重复扣款或重复下单给支付网关 |
| `/user/order/check` | GET | `order.checkStatus` / `checkPaymentStatus` | 🟢 safe | 是 | 纯读；也是核对“响应丢失”的唯一业务依据 |
| `/user/order/cancel` | POST | `order.cancelOrder` | 🟡 safe | 是 | 取消到终态，重复取消无额外副作用 |
| `/user/order/getPaymentMethod` | GET | `order.getPaymentMethods` | 🟢 safe | 是 | 纯读 |
| `/user/coupon/check` | POST | `coupon.check` / `order.checkCoupon` | 🟢 safe | 是 | **只读校验**：仅回报优惠券可用性与金额，不核销（核销发生在 `order/save`） |

### 2.4 邀请（invite）

| 路径 | 方法 | SDK 方法 | RetrySafety | 跨 endpoint 重试 | 理由 |
|---|---|---|---|---|---|
| `/user/invite/fetch` | GET | `invite.getSummary` / `buildInviteLink` | 🟢 safe | 是 | 纯读 |
| **`/user/invite/save`** | **GET** | `invite.createCode` | 🔴 never | 否 | **GET 但改状态**：每次调用新建邀请码，重放会堆积重复码 |
| `/user/invite/details` | GET | `invite.getCommissionRecords` | 🟢 safe | 是 | 纯读 |
| `/user/ticket/withdraw` | POST | `invite.requestWithdrawal` / `ticket.requestWithdrawal` | 🔴 never | 否 | **提现**：资金出账，重复提交会造成重复打款 |

### 2.5 工单 / 公告 / 知识库（ticket / notice / knowledge）

| 路径 | 方法 | SDK 方法 | RetrySafety | 跨 endpoint 重试 | 理由 |
|---|---|---|---|---|---|
| `/user/ticket/fetch` | GET | `ticket.getTickets` / `getTicket` | 🟢 safe | 是 | 纯读 |
| `/user/ticket/save` | POST | `ticket.createTicket` | 🔴 never | 否 | 重放会创建重复工单 |
| `/user/ticket/reply` | POST | `ticket.replyTicket` | 🔴 never | 否 | 重放会把同一条回复重复发进工单 |
| `/user/ticket/close` | POST | `ticket.closeTicket` | 🟡 safe | 是 | 关闭到终态，重复关闭无额外副作用 |
| `/user/notice/fetch` | GET | `notice.getNotices` | 🟢 safe | 是 | 纯读 |
| `/user/knowledge/fetch` | GET | `knowledge.getArticles` / `getArticle` | 🟢 safe | 是 | 纯读 |

### 2.6 续费（仅 v2board）

| 路径 | 方法 | SDK 方法 | RetrySafety | 跨 endpoint 重试 | 理由 |
|---|---|---|---|---|---|
| `/user/newPeriod` | POST | `subscription.requestNewPeriod` | 🔴 never | 否 | 创建续费订单，重放会重复续费 |

---

## 3. ⚠️ 三个“改变状态的 GET”（会颠覆“GET 默认安全”的假设）

| 路径 | 面板 | 为何是 GET | 重放后果 |
|---|---|---|---|
| `/user/resetSecurity` | 两者 | 上游 Laravel 路由就注册为 GET | 每次生成新订阅令牌 → 旧 URL 全部失效 |
| `/user/invite/save` | 两者 | 同上 | 每次新建邀请码 |
| `/user/unbindTelegram` | 仅 v2board | 同上 | 解绑（终态，重复无害） |

**证据**：`test/panels/panel_routes.json` 中三者的 verb 均为 `GET`；`ApiPaths` 里 `userResetSecurity`、`inviteSave`、`userUnbindTelegram` 均无显式 verb，被 `PanelContext.getPayload` 以默认 GET 发出（`panel_context.dart:32-35`、`v2board_invite_api.dart:31`、`v2board_user_api.dart:129`）。

> **行动项（阶段 2）**：`RetrySafety` 必须挂在**端点**而非 `HttpRequest.isGet`。分类表应作为端点的一种属性，与 `ApiPaths` 一一对应，并用测试强制“每个 `ApiPaths` getter 都有分类”，避免新增端点漏标。

---

## 4. “响应丢失”场景的处置策略（规格书 §6 的核心）

> **本节已按真实面板源码复核**（Xboard-master / v2board-master，2026-11-30）。
> 复核发现：`order/save` 在服务端**有部分重复保护**，`transfer` 与发货语义比原先假设更危险。
> 结论（全部 `never`）不变，但理由与处置细节按下文更新。

对 `never` 类请求，**禁止**在任何层自动重放（含换 endpoint）。正确做法是**业务核对**：

```
createOrder / createDepositOrder / newPeriod
  └─ 响应丢失 → 调用 order.getOrders(status: pending) 按 plan/period/时间窗匹配，
     或由宿主先保存最后一次 tradeNo（若有）→ 用 order.getOrder(tradeNo) 核对

checkout（发起支付）
  └─ 响应丢失 → 绝不重发 checkout；改为轮询 order.checkStatus(tradeNo)
     直到终态（已有 payment_watcher 支持）

transfer（佣金划转）
  └─ 响应丢失 → 先查 user.getInfo() 的 commission_balance 与 balance 再决定；
     服务端无任何去重，重放即二次扣减佣金

ticket/withdraw（提现申请）
  └─ 响应丢失 → 查 ticket.getTickets() 是否已生成提现工单，再决定是否重试
```

- `checkStatus` / `getOrders` / `getOrder` 均为 `safe` GET，可安全跨 endpoint 重试，正适合承担核对职责。
- 现有 `watchPaymentStatus` 扩展（`payment_watcher.dart`）已按 `interval` 轮询 `checkStatus`，是正确范式。

### 4.1 源码复核结论

| 端点 | 服务端实际行为 | 对“重放”的含义 |
|---|---|---|
| `order/save` | XBoard `OrderController::save` → `isNotCompleteOrderByUserId`：用户存在 `status ∈ {0,1}`（待付款/处理中）订单时直接失败 | **有部分去重**。但这是「最多一笔未完成订单」，而非幂等键：前一单一旦 `cancel`，重放会**新建另一笔**，金额相同则用户可能为同一笔订单付两次 |
| `order/checkout` | 发起支付网关调用 | 无去重，重放可能重复扣款——**最高危** |
| `transfer` | XBoard `lockForUpdate` 后 `commission_balance -= amount; balance += amount`；V2Board `where commission_balance >= amount → update(...)` | **无任何去重**。重放即二次扣减佣金（V2Board 的余额条件只在余额耗尽时才拦住第二次） |
| `ticket/withdraw` | 仅**创建工单**（不立即出账），出账由后台按工单处理 | 重放会产生**重复工单**，在后台处理时可能造成二次打款 |
| `newPeriod` | 校验流量已用尽、`reset_day`、`reset_period` 后**直接重置订阅** | **无重复保护**。重放会重复续期并重复消耗流量重置 |
| `coupon/check` | `CouponService->check()` 后 `CouponResource` 返回 | **纯校验，不核销**（核销发生在 `order/save`）——`safe` 已获证实 |
| `order/cancel` | 仅当 `status === 0` 时调用 `cancel()` | 重复取消 → 二次返回业务错误（`ApiException`），**不产生额外副作用**——`safe` 成立 |

> **`order/save` 的部分保护不能让客户端标记为可重试。** 它防的是「同一用户同时有多笔未完成订单」，不是「同一请求被提交两次」。响应丢失后重放的全部风险仍在，因此分类保持 `never`。

---


## 5. 幂等键（idempotentWithKey）

- 两面板**当前均未提供**幂等键机制（无 `Idempotency-Key` 头约定，无去重令牌参数）。
- 因此本阶段**不存在**任何可标记为 `idempotentWithKey` 的端点。
- 若后续服务端提供幂等键，需服务端**书面保证**语义（同一键重复提交只产生一次效果）后，才可把 `order/save`、`checkout` 升级到该级别。**属待服务端确认项，不得由客户端单方面启用**。

---

## 6. 重试参数上限（防止请求风暴）

阶段 2 接入重试策略时须硬性约束：

| 参数 | 建议值 | 说明 |
|---|---|---|
| 单请求最大重试次数 | 2 | 仅 `safe` 端点 |
| 总超时预算 | ≤ 2× 正常超时 | 避免多层重试叠加 |
| 退避 | 指数 + 抖动，起始 300ms，封顶 3s | 防惊群 |
| 跨 endpoint 重试 | 仅 `safe`；单次切换即停 | 不在多个地址间反复试探 |
| `429` | 尊重 `Retry-After`，不判死 endpoint | 见规格书 §5.3 |
| 全部 endpoint 不可用 | 立即返回明确错误 + 诊断信息 | 不无限循环 |

---

## 7. 待验证项（依赖真实面板 / 服务端）

| 项 | 状态 |
|---|---|
| `coupon/check` 是否真的不核销优惠券 | 待验证（按上游语义推定只读；需实测确认） |
| `order/check` 的 `status` 数值语义是否与 `payment_status.dart` 的映射一致 | 已按 `OrderStatus` 常量映射，待真实订单验证 |
| `order/save` 是否对相同 `(plan_id, period)` 有服务端去重 | 待验证 |
| `newPeriod` 是否可重复创建 | 待验证 |
| 两面板是否支持幂等键 | 待验证（当前视为不支持） |
