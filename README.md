<p align="center"><img src="docs/images/identity/mole/paper.png" width="104" height="104" alt="Inkmole · 06E 睁眼抱纸条"></p>

# Inkmole

**Mac 上的个人 AI 对话工作台**

在一个原生窗口里切换 ChatGPT、Claude 和 DeepSeek 官网。选择哪些问答留在自己的 Mac 上，日后凭几个字找回原话，读懂当时的想法，接着聊。

**当前开发版**先打开本机记录，每站每次启动默认不保存。已有离线阅读、检索、精选、已有回答对比和网页核对。多目标发送只有本机演练。运行 `make preview` 即可用虚构资料体验阅读器。

[新窗口设计](docs/design.md)已定。单行顶栏、双网页、聊天时右侧查找和个人回顾可在[离线交互样机](docs/workspace/README.md)中体验，尚待原生实现。开发接续请读[实施路线](docs/plan.md)。正式库、加密、迁移和真实多账号仍在设计阶段。

![现有原生阅读器使用合成内容搜索“雨”并定位原文，图中仍有旧版名称](docs/images/search.png)

[浅色阅读](docs/images/reader.png) · [深色阅读](docs/images/reader-dark.png) · [窄窗口](docs/images/reader-small.png) · [搜索步进](docs/images/search-many.png) · [三列对比](docs/images/comparison.png) · [窄窗并排](docs/images/comparison-small.png)

## 从哪开始

| 想做的事 | 入口 |
| --- | --- |
| 看产品定位、保存策略与验证标准 | [产品选择](docs/product.md) |
| 核实已经验收的功能 | [构建、实机与性能证据](docs/acceptance.md) |
| 设计正式数据管理 | [空间与存储](docs/data/storage.md) · [账号与交互](docs/data/identity.md) · [生命周期](docs/data/lifecycle.md) |
| 复核隔离与故障 | [验收场景](docs/data/scenarios.md) · [可重放的内存示例](docs/data/probe.md) |
| 查看定稿和原生现状的区别 | [设计记录](docs/design.md) · [品牌规范](docs/naming.md) |
| 设计同题多发、失败恢复和单路追问 | [对比协议](docs/comparison.md) |
| 了解代码、存储边界与 Rust 取舍 | [架构](docs/architecture.md) |
| 了解独立仓库的来源和独立模型意见 | [决策记录](docs/decision-log.md) |

## 在 Mac 上试用

开发目标 macOS 15.4+，需要 Xcode 26+ 且提供 Swift 6.2+。本机实测环境见[验收](docs/acceptance.md)。先从示例版体验，不需要账号。

```sh
make preview
```

- 按 ⇧⌘K，搜索“雨”，点进第 2 轮，保留一条精选。变更只在示例窗口内存中生效。
- 搜“书店”，用 ⌘G 和 ⇧⌘G 遍历结果。⌃⌘S 收起或显示侧栏。直接点“复制回答”取完整正文，下拉可选“复制提问”。
- 在要比较的回答下点“加入对比”，按 ⇧⌘D 并排阅读。点“回到原文”返回对应轮次。对比台里的“精选”仍指向原回答。
- 在对比台点“同题演练”，选择两至三个目标，检查预览。可以只重试失败列，选用一条后单独追问，再返回比较。示例使用预写内容，改题后只返回本机接收字节数。

退出预览后，`make preview-compact` 会打开 800 × 550 点的三份书店回答。固定左边一份，再从右侧切换另外两份。体验长会话可用 `make preview-long`，搜索“第 512 次”后从末轮回看上下文。

### 试用档案和空间隔离

退出普通预览后运行 `make preview-accounts`。在「个人 / 日常」搜“旧书店”，切到「旅行」后这条结果消失，搜“码头”能看到两轮。切到「工作」后查看周报，再点「锁定示例」。两边故意复用了提问、会话号和本地编号。[查看合成预览](docs/design.md)。

这个入口只用内存示例，不登录网站、不访问开发库。锁定演示用于检查内容隐藏和任务失效，不提供真实身份认证或加密。

## 开发版与本地记录

先用 `lsappinfo find bundleID=com.amberkeeper.macos.dev` 核对所有路径。已有实例时仅用 `make app-build MAC_APP=".build/Review/Inkmole Dev.app"` 编译独立复核包，不启动第二份。无实例且需要使用本人获准的开发环境时，再运行下方命令。

```sh
make app
```

现有 `.build/Inkmole Dev.app` 在中文环境仍显示旧称，产品名将统一为 Inkmole。当前从左下角选择站点后才加载官网。各站独立登录，只在有权使用和留存内容的测试会话中开启保存。

- 第一次打开时若未找到原目录，可仅浏览官网。只有确认“新建空资料库”才会在固定位置创建。若曾保存过记录，请先检查原位置。离线模式只打开已有库。
- **只存提问**在确认官网新提交后保存输入。**提问与精选**允许在离开当前会话或发下一条前选留最新完整回答。**完整问答**也保留可确认的部分回答。
- “核对本页”只比较已显示的内容，不会导入账号全部历史。网页结构变化、极长回答、站点中断和换号仍有风险。不要把开发版当作唯一副本。
- 开发库位于 `~/Library/Application Support/AmberKeeper Dev/Library/Records.sqlite`。使用当前用户文件权限，没有额外数据库加密。登录凭据由 WebKit 管理。每站仅一个账号档案，请勿混用不同人的会话。
- 退出开发版后，`make records` 启动离线阅读入口，不加载官网。

## 验证

```sh
make icons
make test check-brand
make test SWIFT_FLAGS=-O
make app-build SWIFT_FLAGS=-O
make snapshots
make measure-history
make verify
make verify SWIFT_FLAGS=-O
```

这些检查均无需真实账号。`make snapshots` 生成合成内容预览到 `.build/Previews/`。`make measure-history` 在临时 SQLite 库中分别测量 1 千、1 万、10 万轮的读取、分组、首屏离屏绘制、分页、查询 p95 和并发查询时的写入。回环验证还需要 Rust 1.85+、系统 Python 3 和 OpenSSL。测试与回环验证只使用自有页面。没有发布包、自动更新或远端部署。

[原生验证基线](docs/sites.md) · [回环和性能对照](docs/verification.md) · [MIT 许可](LICENSE)
