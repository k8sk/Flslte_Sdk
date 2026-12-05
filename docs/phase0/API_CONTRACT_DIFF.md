# 阶段 0 · 面板接口差异表

> 依据：规格书 §15.1.3「先核对 XBoard 与 Xiao_V2Board 的真实 API 契约，形成接口差异表。
> 没有证据的接口、字段、错误码、健康检查路径一律标记为『待验证』，不得臆造。」

---

## 0. 源码取证进展（2026-11-30 更新）

用户提供了两份源码压缩包，已解压复核：

| 压缩包 | SHA-256 | 内容 |
|---|---|---|
| `Xboard-master.zip` | `b03b584f…311ce` | 上游 **XBoard**（Laravel，`app/Http/Routes/V1`） |
| `v2board-master.zip` | `1cc8cff4…d8e34` | **wyx2685/v2board 分支**（社区常称 XiaoV2board） |

### 0.0.1 关于 Xiao_V2Board 的身份（用户说明 + 源码确认）

用户说明：**Xiao 开发的面板就是 V2Board 的一个分支，没有改名字。**

源码证据与此一致：

- `readme.md` 首行即 `git remote set-url origin https://github.com/wyx2685/v2board`，并自称「本分支」；
- `composer.json` 中的 `name` 仍是 `v2board/v2board`（未改名）；
- 代码结构、路由前缀 `/api/v1`、响应信封与上游 V2Board 完全一致。

因此 **Xiao_V2Board 的契约以本目录的 `v2board-master` 为准**，不再视为「无源码」。
先前阶段 0 报告中的「Xiao_V2Board 契约待验证」结论已作废，以本文件为准。

| 目标 | 状态 |
|---|---|
| XBoard 路由 / verb / 副作用 | ✅ **已用源码证实** |
| V2Board 路由 / verb / 副作用 | ✅ **已用源码证实** |
| **Xiao_V2Board（= 本 v2board 分支）契约** | ✅ **已用源码证实**（见 §0.3 的字段与路由核验） |

已用真实源码重新生成 `test/panels/panel_routes.json`（`dart run tool/sync_routes.dart`），结果与此前 checked-in 的清单**逐条完全一致**（54 xboard / 50 v2board，零增删）。这独立证实了清单的准确性。

---


## 0.1 已证实的关键事实（源码证据）

| 事实 | 证据 |
|---|---|
| `resetSecurity`、`invite/save`、`unbindTelegram` 是 **GET** | `UserRoute.php`：`$router->get('/resetSecurity' …)`、`$router->get('/invite/save' …)` |
| `resetSecurity` 确实**改状态**（轮换 `uuid` + `token`） | `UserController::resetSecurity`：`$user->uuid = Helper::guid(true); $user->token = Helper::guid();` |
| `invite/save` 确实**新建邀请码** | `InviteController::save`：`new InviteCode(); … $inviteCode->code = Helper::randomChar(8);` |
| `coupon/check` **只校验不核销** | `CouponController::check`：`$couponService->check(); return $this->success(...)`，无写库 |
| `order/save` 有**部分**重复保护 | `UserService::isNotCompleteOrderByUserId`：存在 `status ∈ {0,1}` 订单时拒绝 |
| `transfer` **无任何去重**，重放即二次扣减 | XBoard：`$user->commission_balance -= $amount`；V2Board：`where('commission_balance','>=',…)` 后 `update(...)` |
| `ticket/withdraw` 仅**建工单**，不立即出账 | 两面板均在事务内 `Ticket::create(...)` / `createTicket(...)` |
| `newPeriod` **无重复保护**，直接重置订阅 | `UserController::newPeriod`：无未完成订单校验，直接改 `transfer_enable`/流量 |
| `order/cancel` 仅 `status === 0` 可取消 | `OrderController::cancel`：`if ($order->status !== 0) return fail(...)` |
| XBoard **无** `unbindTelegram` 端点 | 全仓 `grep unbindTelegram` 无结果——与 `XboardPaths.userUnbindTelegram => null` 一致 |

---

## 0.2 Xiao_V2Board（本 v2board 分支）契约核验

### 0.2.1 字段级核验（全部通过）

| SDK 假设 | 源码事实 | 结论 |
|---|---|---|
| V2Board `getActiveSession` 返回 **map**（以 GUID 为键） | `AuthService::getSessions()` → `(array) Cache::get("USER_SESSIONS")`，写入时 `$sessions[$guid] = $meta` | ✅ 正确 |
| 会话元数据键为 `ua` / `login_at` | `addSession(... ['ip'=>…, 'login_at'=>time(), 'ua'=>$request->userAgent(), 'auth_data'=>…])` | ✅ 正确 |
| 订单退款字段为 `refund_amount` | `OrderService` 使用 `$order->refund_amount`、`$order->surplus_amount` | ✅ 正确 |
| 无 `unbindTelegram` 于 XBoard、有于 V2Board | XBoard 全仓无该路由；本分支 `UserRoute` 有 `get('/unbindTelegram')` | ✅ 正确 |
| 错误以 HTTP 500 承载业务失败 | 控制器统一 `abort(500, __('…'))` | ✅ 正确（故 `TransportClassifier` 不把普通 500 视为端点故障） |

### 0.2.2 分支独有的路由（SDK 当前**未**包装）

本分支的 `/api/v1` 客户端路由是上游的**超集**。以下路由存在但 SDK 没有对应 API：

| 路由 | 方法 | 语义 | SDK 现状 |
|---|---|---|---|
| `/user/checkLogin` | GET | 返回 `{is_login: bool, is_admin?: true}` | 未包装 |
| `/user/telegram/getBotInfo` | GET | 返回 `{username}`（Telegram bot 名） | 未包装 |
| `/user/knowledge/getCategory` | GET | 知识库分类列表 | 未包装 |
| `/user/server/fetch` | GET | 服务端/节点列表 | 未包装（属节点域，可能越界） |
| `/user/redeemgiftcard` | POST | 礼品卡兑换（**改状态**） | 未包装（`supportsGiftCard = false`，刻意不暴露） |
| `/passport/auth/token2Login` | GET | Token 换取登录 | 未包装 |
| `/passport/comm/pv` | POST | 访问计数 | 未包装（遥测类） |

### 0.2.3 分支独有的字段（Acme 等下游二开会用到）

| 字段 | 位置 | 说明 | SDK 现状 |
|---|---|---|---|
| `is_admin` | `checkLogin` 响应 | 标记管理员 | `ResponseKey.isAdmin` 已声明但未在 API 中使用 |
| `checkLogin.is_login` | 同上 | 轻量登录态探测 | 可用现有 `user.getInfo` 的 401 替代 |

### 0.2.4 阶段 4 的实际范围

既然 Xiao_V2Board ≡ 本 v2board 分支，原计划的「新建 Xiao adapter」**不必要**——`V2boardApi` 已按本分支的契约实现，且 §0.2.1 的字段核验全部通过。阶段 4 的剩余工作收敛为：

1. **补齐上表分支独有端点的包装**（按需，需先确认产品是否需要）；
2. `PanelType` 是否要新增 `xiaoV2Board` 别名，使宿主可用该名字初始化——**建议加**，因为它能让配置文件里写 `"xiaoV2Board"` 的部署直接可用，内部仍解析到 V2Board profile；
3. 为新增端点补 `pathSafety` 分类与测试。

> 若产品不需要额外端点，阶段 4 可缩减为「别名 + 文档」，无需新建适配器。

---




## 1. 已知差异（XBoard vs V2Board，有代码 + 路由清单证据）

| 维度 | XBoard | V2Board | 证据 |
|---|---|---|---|
| 面板标识 | `xboard` | `v2board` | `panel_type.dart` |
| 认证头 | `Authorization: Bearer <token>` | `Authorization: <token>`（原始 JWT） | `xboard_profile.dart:34`、`v2board_profile.dart:33`、`AuthHeaderStyle` |
| 成功信封 | `{status, message, data, error}` | `{data: ...}` | `XboardEnvelopeParser` / `V2boardEnvelopeParser` |
| 失败表达 | 业务码 + HTTP 状态 | 多为 HTTP 500 + `{message}` | `v2board_profile.dart:26-28`、`docs/FLCLASH_INTEGRATION.md` §7「不要按状态码分类」 |
| 套餐计价 | 分（`PriceFormat.cents`） | 分 | 两者 `priceFormat = cents` |
| 公告分页 | 固定 5 条，忽略 `pageSize` | 客户端可选 | `xboard_profile.dart:46`、`xboard_notice_api.dart` |
| 充值（deposit） | 不支持（`createDepositOrder` 抛 Unsupported） | 支持（`order/save` + `plan_id=0`） | `xboard_order_api.dart:64`、`v2board_order_api.dart:68-83` |
| 自动续费偏好 | 不支持 | 支持 | `capabilities.supportsAutoRenewal` |
| 解绑 Telegram | 无端点 | `GET /user/unbindTelegram` | `xboard_paths.dart:60`、`v2board_paths.dart:60` |
| 续期（newPeriod） | 无端点 | `POST /user/newPeriod` | `endpoint_contract_test.dart:138-144` |
| 在线设备（alive_ip） | 不暴露 | 暴露 | `capabilities.exposesOnlineDevices` |
| 会话列表 | `GET /user/getActiveSession` 返回**列表** | 同路径返回**以 GUID 为键的 Map** | `xboard_user_api.dart:76`、`v2board_user_api.dart:78-97` |
| 订单退款字段 | `surplus_credit` | `refund_amount` | `v2board_order_api.dart:16-18` 注释 |
| 发送验证码参数 | 仅 `email` | 额外 `is_forget` | `xboard_auth_api.dart:53`、`v2board_auth_api.dart:58-61` |
| 快速登录 URL | `POST /passport/auth/getQuickLoginUrl` | 同名端点存在 | `panel_routes.json` |
| 工单关闭/回复 | 同名端点 | 同名端点 | `panel_routes.json` |

### 1.1 共享路径（两面板一致，清单已证）

`/guest/comm/config`、`/passport/auth/{login,register,forget,getQuickLoginUrl}`、
`/passport/comm/sendEmailVerify`、`/user/{info,getStat,getSubscribe,update,changePassword,
resetSecurity,transfer,getActiveSession,removeActiveSession,comm/config}`、
`/user/plan/fetch`、`/user/order/{fetch,detail,save,checkout,check,cancel,getPaymentMethod}`、
`/user/coupon/check`、`/user/invite/{fetch,save,details}`、`/user/notice/fetch`、
`/user/ticket/{fetch,save,reply,close,withdraw}`、`/user/knowledge/fetch`、
`/user/stat/getTrafficLog`。

---

## 2. Xiao_V2Board 待验证清单（必须逐项取证）

> 推测线索：Xiao_V2Board 名称接近 V2Board，**可能**基于 V2Board fork。但规格书明确：
> 「不能仅凭名称相似就假设兼容」。以下每一项在取证前均为「待验证」。

| # | 项目 | 取证方式 | 影响 |
|---|---|---|---|
| 1 | API 前缀是否为 `/api/v1` | 路由文件 / 抓包 | 若不同，所有路径作废 |
| 2 | 认证头格式：`Bearer` 还是原始 token | 抓包 / 源码 | 决定 `AuthHeaderStyle` |
| 3 | 认证端点路由（login/register/forget/…） | 路由文件 | 决定是否复用 `V2boardAuthApi` |
| 4 | 响应信封：`{data}` 还是 `{status,message,data,error}` | 抓包 | 决定 `EnvelopeParser` |
| 5 | 业务错误码表 / 是否统一 500 | 源码 / 抓包 | 决定 `ExceptionMapper` 映射 |
| 6 | 套餐价格单位（分 / 元 / 浮点） | 抓包 | 决定 `PriceFormat` |
| 7 | 订单 `status` 数值与 `OrderStatus` 常量是否一致 | 源码 | 决定 `PaymentStatus` 映射 |
| 8 | 是否存在充值 / 续期 / 解绑 Telegram / 会话列表 | 路由文件 | 决定 `Capabilities` |
| 9 | 会话列表返回 list 还是 map | 抓包 | 决定 `UserApi.getSessions` 实现 |
| 10 | 邀请码、优惠券、工单端点是否存在及语义 | 路由文件 | 决定 Invite/Coupon/Ticket 重用 |
| 11 | 是否存在**专用健康检查接口**（如 `/health`） | 路由文件 | 决定阶段 1 健康探测用专用接口还是只读接口 |
| 12 | 3 个「改变状态的 GET」在 Xiao_V2Board 上是否同样是 GET | 路由文件 | 决定 RetrySafety 分类 |
| 13 | 是否支持幂等键 | 服务端确认 | 决定能否 `idempotentWithKey` |
| 14 | 订阅 URL 的域名是否与 API 域名同源 | 抓包 | 决定故障转移时能否替换（规格书 §9 明确：不得擅自替换） |

### 2.1 建议的取证流程

1. 拿到 Xiao_V2Board 后端源码，用 `tool/sync_routes.dart` 同款方式生成 `xiao_v2board` 路由 JSON；
2. 用真实实例抓一组请求/响应（登录、取 info、取套餐、下单、checkout、check）；
3. 逐项填入上表，**能复用的复用 `V2boardApi` 实现，确需差异才新建 `xiao_v2board/` 适配器**；
4. 只有在 1–13 项取证完成后，才允许改动 `PanelType` 枚举与 `PanelRegistry`。

---

## 3. 健康检查契约（阶段 1 依赖，当前全部待验证）

规格书 §4.5 明确：「若面板没有专用健康接口，应使用经过验证的只读接口；不要假设一定存在 `/api/health`。」

| 面板 | 是否有专用健康接口 | 候选探测路径 | 状态 |
|---|---|---|---|
| XBoard | 待验证 | 若无：`GET /api/v1/guest/comm/config`（公开、纯读、不需令牌） | 待验证 |
| V2Board | 待验证 | 若无：`GET /api/v1/guest/comm/config` | 待验证 |
| Xiao_V2Board | 待验证 | — | 待验证 |

> 阶段 1 实现时应把「探测路径」做成 `panels.json` 的可配置项，默认回退到 `guest/comm/config`，并允许服务端下发覆盖。

---

## 4. 集群一致性契约（阶段 2 依赖，待服务端确认）

规格书 §4.5 要求 `panels.json` 含 `expected_cluster_id`，§8 要求「API endpoint 必须属于同一业务集群」。

| 能力 | 面板是否提供 | 状态 |
|---|---|---|
| 可公开读取的集群标识（如 `cluster_id`/站点指纹） | 未知 | **待验证** |
| 多域名是否共享同一认证域与用户库 | 未知 | **待验证（需服务端确认）** |

> 这是**客户端无法独立完成**的事项：如果面板没有任何可验证的集群身份，客户端就无法在「切换 endpoint 后令牌仍然有效」上取得确定证据。
> 阶段 2 的客户端侧只能做到：把 `panels.json` 中声明的 `cluster_id` 当作**授权白名单**（只对声明过的 Origin 发令牌），而**不能**证明两个域名背后是同一用户库。
> 该风险须在阶段 2 报告中如实标注为「依赖服务端提供集群身份探测能力」。
