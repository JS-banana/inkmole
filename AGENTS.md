# AmberKeeper for Mac 协作入口

这是独立 Git 项目 `amberkeeper-mac`，不在 Electron 工作区下进行开发。`AGENTS.md` 是本项目唯一规则入口，`CLAUDE.md` 只引用它。版本号只用于阶段，不能写进应用持久路径。新工作先核对当前 Git 状态，保留已有改动。

## 从用户任务进入

| 任务 | 先读 | 代码 |
| --- | --- | --- |
| 产品目标、历史与精选 | [产品语义](CONTEXT.md) · [产品选择](docs/product.md) | `App/Library` 与 `App/Workbench.swift` |
| 窗口、交互、视觉 | [设计记录](docs/design.md) | `App/UI`、`App/Application.swift`、`Preview/Gallery.swift` |
| 站点、账号、权限、保存范围 | [架构](docs/architecture.md) · [既有三站实测](docs/sites.md) | `App/Browser` |
| 同题多发与比较 | [对比协议](docs/comparison.md) | `App/Compare`。网页核对位于 `App/Browser/Compare.*`，用途不同 |
| 后续优先级与约束 | [路线图](docs/plan.md) · [验收证据](docs/acceptance.md) · [仓库来源](docs/decision-log.md) | 以当前分支的实际代码为准 |

## 工作约束

- Swift 6 主执行器默认隔离，macOS 15.4+。使用项目 Makefile，AppKit 窗口承载 SwiftUI，真实网页使用 WKWebView，持久化通过系统 SQLite。Rust 和 HTTPS 服务器限自有回环验证。无现成调用方时不引入其他运行时、抽象层或包管理器。
- 每个站点按需创建视图，身份和登录数据由其 WebKit 档案管理。切站保留来源，关闭保存必须取消任务和监听。UI 焦点不决定消息归属。弹窗只复用传入配置，不读取用户凭据。
- 官网仅验证获准的测试会话。未知渠道保持禁用。普通浏览、提问记录、回答留存、只读核对、向多个目的地发送各有自己的授权边界。演练必须与真实发送、模型额度和资料库隔离，严禁在测试中自动点击真实官网发送按钮。
- 新提问按独立 ID 和原始 UTF-8 保存，同文不合并，草稿不落库。缺失页面片段不得删除、补写或覆盖存量。只存提问和未选回答不可通过日志、索引、缓存或核对路径变相留存。不处理隐藏推理。第三方网页一律视为不可信输入。
- 开发版身份 `com.amberkeeper.macos.dev`、站点 UUID 与 `AmberKeeper Dev/Library/Records.sqlite` 维持现状。不搬运 Cookie，不触碰 Electron 数据。资料库打开失败必须显式报错，不创建替代空库。不得对用户资料做破坏性试验。
- 变更存储根、登录分区、表结构、依赖或运行时版本、发行行为、删除留存数据、建立远端或对外推送前取得明确授权。不要改生成产物、密钥、私有配置；提交前仅纳入任务所需文件。独立咨询记录留在忽略的 `.dispatch/` 内。
- 真实对话、账号、会话 ID、网络正文、私有截图不得进入仓库。演示数据使用手写合成内容。开发身份、预览身份和验证身份必须分开，禁止两个仓库的开发版同时占用同一份用户档案。

## 验证与交付

1. 改模型、保存、JS 或多站逻辑时同步行为检查，先运行 `make test`，再运行 `make test SWIFT_FLAGS=-O`。新用例放在 `Tests/`，不访问真实站点。原验证分支的固定样本只用于本机回归。调整检索时以 `make measure-history` 对比合成语料的耗时，分开报告检索、加载与绘制。
2. 开发版构建用 `make app-build` 和 `make app-build SWIFT_FLAGS=-O`。开发进程在运行时不要覆盖其包。UI 先走 `make snapshots` 和 `make preview`，检查窄屏、主题、空态、失败和键盘路径。保持 `docs/images/` 的精选合成截图与实际来源一致。
3. 涉及浏览器、并发或隔离时运行 `make verify` 和 `make verify SWIFT_FLAGS=-O`。仅允许自有回环主机、临时端口与测试证书，不修改系统代理、钥匙串或 Safari。回环结果不代表真实站点已通过。
4. 按[验收](docs/acceptance.md)分别列出代码构建、本机测试、原生窗口观察、真实站点与未验证项目。对外登录由用户自己完成。改产品边界时同步文档与测试，检查链接、`git diff --check` 和未跟踪文件。
