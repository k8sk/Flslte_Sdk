# flslte_sdk 文档索引

> 先读哪个、按什么顺序读。

---

## 如果你是「接入方」（在 App 里用这个 SDK）

**只读一份就够**：

| 文档 | 内容 |
|---|---|
| **[INTEGRATION_GUIDE.md](INTEGRATION_GUIDE.md)** | 完整接入指南：安装、初始化、令牌、全部 API、模型字段、错误处理、业务流示例 |

读完之后你能做到：

- 完成登录 → 读订阅 → 购买套餐 → 支付轮询的完整链路
- 正确处理金额（分）、流量（字节）、套餐容量（GB）三套单位
- 用 `capabilities` 适配 XBoard / V2Board 的差异
- 正确实现令牌的安全存储

**不需要**读源码。

---

## 如果你要「接进 FlClash」

| 文档 | 内容 |
|---|---|
| [FLCLASH_INTEGRATION.md](FLCLASH_INTEGRATION.md) | 职责边界、宿主 Dio 注入、Riverpod 包装、闭环流程 |

令牌存储一章以 `INTEGRATION_GUIDE.md` 第 6 节为准：`FLCLASH_INTEGRATION.md`
写于 `TokenSecurity` 三档枚举之前。

---

## 如果你是「维护 SDK 的人」

| 顺序 | 文档 | 用途 |
|---|---|---|
| 1 | [STANDARDS.md](STANDARDS.md) | 工程规范：依赖方向、命名、代码规模、禁止事项 |

分层规则、硬编码与端点契约由测试机械强制，见下方「快速自检命令」。

---

## 代码结构速览

```
lib/
├── flslte_sdk.dart              公开出口（只从这里 import）
└── src/
    ├── sdk/                     门面 + 资源装配
    ├── core/
    │   ├── auth/                令牌管理、存储契约、安全等级
    │   ├── config/              配置 + 常量（路径/状态码/单位/文案）
    │   ├── http/                单出口 HttpClient + 3 个拦截器
    │   ├── network/             端点管理：Resolver、健康探测、选择器、重试策略
    │   ├── remote_config/       远程配置：JCS、Ed25519 验签、镜像、原子快照
    │   ├── update/              版本比较、更新决策、下载与包签名验证
    │   ├── response/            统一信封 + 面板解析器接口
    │   ├── error/               10 类异常 + 映射器
    │   ├── logging/
    │   └── utils/               JSON 读取、价格/流量编解码
    ├── contracts/               11 个纯接口（无实现、无依赖）
    ├── models/                  19 个不可变模型
    └── panels/
        ├── panel_type.dart      xboard | v2board（含 xiaoV2Board 别名）
        ├── path_safety.dart     每个端点的重试安全性分类
        ├── panel_profile.dart   面板策略值对象
        ├── panel_registry.dart  唯一同时知道两个面板的文件
        ├── xboard/              路径 + 信封解析 + 11 个 API
        └── v2board/             同上
```

**依赖方向**：`sdk → panels → contracts → models`，`panels → core`，单向无环。

**唯一入口**：`import 'package:flslte_sdk/flslte_sdk.dart';`

---

## 快速自检命令

```bash
flutter pub get
flutter analyze          # 应为 No issues found
flutter test             # 363 条，全部离线
```

`test/arch/` 下的两组用例强制架构约束：

- `layering_test.dart` —— 分层方向与面板隔离
- `no_hardcoded_fields_test.dart` —— wire 字段名、状态码、端点路径不得内联

`test/panels/endpoint_contract_test.dart` 对照 `panel_routes.json` 检查 SDK 调用的每个
路径都由面板提供；该清单由 `tool/sync_routes.dart` 从面板后端路由文件生成。

---

## 关键约束（改代码前必读）

| 约束 | 说明 |
|---|---|
| 禁止硬编码 | 路径、状态码、超时、文案、单位、wire 字段名必须进常量类 |
| 面板零交叉 | `v2board/` 不得 import `xboard/`，反之亦然 |
| 文件 ≤ 200 行 | 超出必须拆分 |
| 方法 ≤ 40 行 | 优先 ≤ 30 |
| 嵌套 ≤ 3 层 | 用 early return |
| 无代码生成 | 不用 freezed / build_runner，模型手写 |
| 令牌相关 | 不进日志、不用 `toString` 输出、不当普通字符串处理 |

详见 [STANDARDS.md](STANDARDS.md) 第 12 节的提交自检清单。
