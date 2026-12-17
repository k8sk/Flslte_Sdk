# 开发进度

## 已完成

- SDK 支持多个远程配置镜像、签名校验、generation 防回滚与镜像冲突拒绝。
- `panels.json` 支持多个 API endpoint、优先级、健康探测和请求级故障转移。
- 启动先构造内置 fallback、校验缓存，再后台刷新；单次配置请求有超时。
- 缓存签名与文件哈希在恢复时重新验证；缓存损坏时可从远端修复相同 generation。
- 远端 API 探测全部失败时保留当前可用 resolver。
- SDK 接受 `RemoteConfigSource`，刷新时原地替换 resolver，并同步更新认证 origin allowlist。
- 提供 `PrefsSnapshotStore`，将完整配置快照写入一个 preference value。
- 新增远程配置接入文档和端到端集成测试。
- SDK 初始化失败时释放已创建的远程 source 与网络资源。
- 静态分析通过，418 条全量测试通过；测试文件按职责拆分并符合 300 行上限。

## 后续

- 在 FlClash 宿主注入正式配置镜像、公钥、代理 fetcher、只读健康探测和 secure token store。
- 发布系统需提供 Ed25519 签名、镜像同步和 generation 发布流程。
