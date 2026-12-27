# 原生 Mac 项目协作入口

此仓库为独立 Git 项目 `amberkeeper-mac`。先核对 `git rev-parse --show-toplevel` 和 `git status -sb`，保留现有改动。若仍在 Electron 仓库或旧验证工作树，不要在那里实施本项目任务。`AGENTS.md` 是唯一规则入口，`CLAUDE.md` 只引用它。

**接续任务**　多步工作先读 [产品语义](CONTEXT.md) 与 [当前任务和实施顺序](docs/plan.md)。用户只说“继续”时从路线图取下一步，完成阶段时同步该入口与[验收证据](docs/acceptance.md)。分支和提交以 Git 为准。新会话不以缺少旧聊天上下文为由重做登录、抓取历史或改写存量。

## 按任务读取

| 任务 | 依据与边界 |
| --- | --- |
| 产品定位、默认留存、体验判断 | [产品选择](docs/product.md) · [设计记录](docs/design.md) · [仓库来源](docs/decision-log.md) |
| 名称、应用标识和品牌 | [命名提案](docs/naming.md)。AmberKeeper 仍是运行名称，候选未定，不全局替换路径、标识或密钥引用 |
| 当前实现、平台和工程入口 | [运行架构](docs/architecture.md)。Swift 6 默认主执行器隔离，macOS 15.4+，AppKit、SwiftUI、WKWebView、系统 SQLite。遵循 Makefile，不为未使用的扩展点引入依赖 |
| 正式数据存储 | [存储合同](docs/data/storage.md) · [内存推演](docs/data/probe.md)。文档样本不能作为迁移脚本，现有库没有正式版的新表或字段 |
| 同站账号、档案、导航和切换 | [身份与交互](docs/data/identity.md) · [隔离用例](docs/data/scenarios.md)。当前仍每站一份环境，WebKit UUID 不能证明账号身份 |
| 导出、废纸篓、备份、迁移与恢复 | [生命周期](docs/data/lifecycle.md) · [故障用例](docs/data/scenarios.md)。退出、清登录数据与删记录是独立动作 |
| 多站与核对 | [对比协议](docs/comparison.md)。`App/Compare` 管已有回答和同题演练，`App/Browser/Compare.*` 只核对网页。受控回环与真实投递分开 |
| 站点及浏览器实测 | [三站基线](docs/sites.md) · [隔离回环](docs/verification.md)。申明实际验证的渠道与版本 |

## 不可混淆的边界

- 代码与验收描述**已实现**。正式设计、默认值建议、演练和内存样本均不等于用户批准，也不能作为功能已上线的证据。先做隔离样本与可逆实现，再按范围落实持久化。
- 各站按需创建独立视图。切站保留来源与任务，关闭保存取消监听与待选正文。弹窗沿用 WebKit 传入配置。页面数据不可信，主机、路径、实例、文档、身份和授权必须逐层验证。焦点不决定记录归属，未确认身份不自动关联存量。
- 新提交独立 ID，保留输入原始 UTF-8，同文不合并，草稿不入库。只存提问与未精选正文不得经日志、索引、缓存、导出或核对路径变相留存。不处理隐藏推理。局部页面不删除、不自动补齐已有数据。
- 真实站点仅在有授权的测试会话中操作，登录由用户完成。普通浏览、保存、单次核对、代填、代发分别核实权限。未知能力保持禁用，不用自动测试点击官网发送。演练与真实账号、额度和存储隔离。
- 路径中不用版本、用户名、模型或临时阶段名称。开发身份 `com.amberkeeper.macos.dev`、固定站点 UUID、`AmberKeeper Dev/Library/Records.sqlite` 保持原样。不要迁移 Cookie、探测 Electron 数据或同开两份开发实例。预期存在的资料库打不开时停止并报错，不能在新位置静默建库。不得对真实资料做破坏性测试。
- **另行确认**　存储根、登录分区、正式身份、数据库结构、依赖或运行时版本、发行行为、真实数据迁移与删除、创建远端、推送和发布。未取得相关授权时，在不触及该边界的范围内继续设计和验证。
- 不手改生成产物、私有配置、密钥。使用合成内容做演示。真实对话、账号、会话 ID、网络正文、私有截图不得入仓。独立咨询记录保留在已忽略的 `.dispatch/`。只提交任务相关内容。

## 验证与交付

1. 改模型、保存、网页规则、检索或比较时补 `Tests/` 行为用例，接入 `Tests/Main.swift`。运行 `make test` 与 `make test SWIFT_FLAGS=-O`。检索性能用 `make measure-history`，分开报告查询、加载和渲染。
2. 开发构建用 `make app-build` 与 `make app-build SWIFT_FLAGS=-O`。当前包在运行时用 `make app-build MAC_APP=.build/Review/AmberKeeperDev.app` 单独编译，不启动第二个开发实例。预览用 `make snapshots` 与 `make preview`，核对窄屏、主题、空态、故障和键盘操作。精选合成预览放在 `docs/images/`。
3. 涉及浏览器、并发或隔离时运行 `make verify` 和 `make verify SWIFT_FLAGS=-O`。Rust 与临时 HTTPS 服务限自有回环源，不修改系统信任、代理、钥匙串或 Safari。验证结束清理本次临时环境。
4. 变更交互或技术边界同步对应文档、测试和路由。文档任务要核对本地链接、引用命令、状态与授权边界。交付检查 `git diff --check`、未跟踪文件和运行中任务，区分实测、推断、未覆盖项。做了什么与未做什么均需如实说明。
