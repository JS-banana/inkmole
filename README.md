<p align="center"><img src="docs/images/identity/mole/paper.png" width="104" height="104" alt="Inkmole · 06E 睁眼抱纸条"></p>

# Inkmole

**Mac 上的个人 AI 对话工作台**

在一个原生窗口里切换 ChatGPT、Claude 和 DeepSeek 官网。选择哪些问答留在自己的 Mac 上，日后凭几个字找回原话，读懂当时的想法，接着聊。

[公共源码](https://github.com/JS-banana/inkmole) · [MIT 许可](LICENSE) · [离线体验](#在-mac-上试用) · [下载开发版](#下载开发版)

**开发版**打开聊天选站页。选站后才加载对应官网，每站每次启动默认不保存。可并排两站，也可以一边聊天一边查本机原话。书本入口保留离线阅读、检索、精选、已存回答对比。多目标发送只有本机演练。

[定稿](docs/design.md)和[离线交互样机](docs/workspace/README.md)用于对照。按[实施路线](docs/plan.md)继续开发。回顾、后记、废纸篓和导出校验仅限合成示例。正式库、加密、迁移和真实多账号仍在设计阶段。

![Inkmole 书店合成预览，原生顶栏和非持久网页](docs/images/native/chat.png)

[首次选站](docs/images/native/start.png) · [窄窗深色](docs/images/native/chat-small.png) · [原生标志](docs/images/native/service-marks.png) · [边聊边查](docs/images/native/lookup-reader.png) · [双网页](docs/images/native/split.png) · [回顾](docs/images/native/recap.png) · [资料导出演练](docs/images/native/export.png)

## 从哪开始

| 想做的事 | 入口 |
| --- | --- |
| 看产品定位、保存策略与验证标准 | [产品选择](docs/product.md) |
| 核实已经验收的功能 | [联合验收与性能](docs/acceptance.md#native-verification) · [各阶段实测](docs/acceptance.md) |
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

- 预览打开“海边书店”的合成网页，只输入虚构文字。ChatGPT 预设问答文字，Claude 只存提问，DeepSeek 不保存。按 ⌘1–3 切站，⌘0 进入本机记录，⌘, 查看范围。预览不会打开真实官网或开发资料库。退出后再运行其他预览入口。
- 在 ChatGPT 草稿里选几个字，⇧⌘K 搜“周六”，点 Claude 第 2 轮。Esc 回到原选区。宽窗在右侧查看，窄窗临时占主区。可从查找中的书本转入本机长读。
- `make preview-library` 直接查看合成记录。左栏导出全部可见会话，右上针对当前会话。选择角色和格式后可校验临时文件，随后自动清理。每轮的更多菜单可单独移除回答。废纸篓中先恢复会话，再单独恢复之前移除的回答。
- 点任一原轮旁的加号加入回顾。按 ⌘0，切到「回顾」查看，或用 `make preview-recap` 直接打开示例。试试「只看我说的」、后记与返回原文。仅限合成内存，锁定、换空间或退出会清空。
- `make preview-pair` 直接打开两站。普通预览可点并排按钮选择第二站。两列独立输入，查找暂时收起另一列，缩到 1080 pt 以下退回单页，放宽后恢复。
- `make preview-first` 从空白资料库体验选站。`make preview-small` 体验 800 × 550 点聊天。`make preview-reader` 使用原阅读器样本，可按 ⇧⌘K 搜“雨”，点进第 2 轮。
- 搜“书店”，用 ⌘G 和 ⇧⌘G 遍历结果。⌃⌘S 收起或显示侧栏。直接点“复制回答”取完整正文，下拉可选“复制提问”。
- 在要比较的回答下点“加入对比”，按 ⇧⌘D 并排阅读。点“回到原文”返回对应轮次。对比台里的“精选”仍指向原回答。
- 在对比台点“同题演练”，选择两至三个目标，检查预览。可以只重试失败列，选用一条后单独追问，再返回比较。示例使用预写内容，改题后只返回本机接收字节数。

退出预览后，`make preview-compact` 会打开 800 × 550 点的三份书店回答。固定左边一份，再从右侧切换另外两份。体验长会话可用 `make preview-long`，搜“第 512 次”回看上下文，或搜“钥匙”定位第 511 轮长回答末尾。

`make preview-study` 打开 60 段会话的本机找回样本，体验相同提问、不同来源和旧话干扰。见[走查说明](docs/workspace/README.md)。

### 试用档案和空间隔离

退出普通预览后运行 `make preview-accounts`。在「个人 / 日常」搜“旧书店”，切到「旅行」后这条结果消失，搜“码头”能看到两轮。切到「工作」后查看周报，再点「锁定示例」。两边故意复用了提问、会话号和本地编号。[查看合成预览](docs/design.md)。

这个入口只用内存示例，不登录网站、不访问开发库。锁定演示用于检查内容隐藏和任务失效，不提供真实身份认证或加密。

## 下载开发版

1. 登录 GitHub，打开 [Build Inkmole Dev](https://github.com/JS-banana/inkmole/actions/workflows/build.yml)，选择 `main` 上最近一次成功的运行。核对提交后，从运行摘要或 Artifacts 下载。测试包保留 30 天。
2. 解开外层压缩包，在含 `SHA256SUMS` 的目录运行 `shasum -a 256 -c SHA256SUMS`。确认 ZIP 和 DMG 均为 `OK`。
3. 两种格式包含同一份 `Inkmole Dev.app`，目标为 Apple 芯片和 Intel 的 macOS 15.4+。先退出已有开发版，然后解开 ZIP 或从 DMG 拖到「应用程序」。

**开发版使用临时签名，未经过 Apple 公证，macOS 可能阻止打开。** 可按下节从源码构建。此包沿用本机已有的开发资料库和各站登录环境。只想体验虚构内容时，请使用上方的 `make preview`。

## 开发版与本地记录

先用 `lsappinfo find bundleID=com.amberkeeper.macos.dev` 核对所有路径。已有实例时仅用 `make app-build MAC_APP=".build/Review/Inkmole Dev.app"` 编译独立复核包，不启动第二份。无实例且需要使用本人获准的开发环境时，再运行下方命令。

```sh
make app
```

开发包为 `.build/Inkmole Dev.app`。点击顶部标志或使用快捷键选站。点顶栏的来源可查看保存、核对或重载。各站独立登录，只在有权使用和留存内容的测试会话中开启保存。

- 点顶部来源或按 ⌘, 选择范围并确认。开发版只适用于获准的测试会话，尚未开站时只能预选。单独暂停与暂停全部相互独立。恢复仅针对获准的新提交，不补录旧内容。
- 第一次打开时若未找到原目录，可仅浏览官网。只有确认“新建空资料库”才会在固定位置创建。若曾保存过记录，请先检查原位置。离线模式只打开已有库。
- **只存提问**在确认官网新提交后保存输入。**提问与精选**允许在离开当前会话或发下一条前选留最新完整回答。**问答文字**也保留可确认的部分回答。
- “核对本页”只比较已显示的内容，不会导入账号全部历史。网页结构变化、极长回答、站点中断和换号仍有风险。不要把开发版当作唯一副本。
- 开发库位于 `~/Library/Application Support/AmberKeeper Dev/Library/Records.sqlite`。使用当前用户文件权限，没有额外数据库加密。登录凭据由 WebKit 管理。每站仅一个账号档案，请勿混用不同人的会话。
- 退出开发版后，`make records` 启动离线阅读入口，不加载官网。

## 验证

```sh
make icons
make test check-brand check-isolation
make test SWIFT_FLAGS=-O
make app-build
make app-build SWIFT_FLAGS=-O
make snapshots
make preview preview-pair preview-recap preview-library CHECK_WINDOW=1
make measure-history
make measure-workspace
make check-residence
make verify
make verify SWIFT_FLAGS=-O
make check-bundles
```

这些检查均无需真实账号。`make snapshots` 生成合成内容预览到 `.build/Previews/`。`make measure-history` 在临时 SQLite 库中分别测量 1 千、1 万、10 万轮的读取、分组、首屏离屏绘制、分页、查询 p95 和并发查询时的写入。`make measure-workspace` 只启动预览包，分开报告示例页面可输入等待、驻留切换、快照和空闲成本。`make check-residence` 检查三页静置后首次提交的归属。不要和其他构建并行测量。回环验证还需要 Rust 1.85+、系统 Python 3 和 OpenSSL。测试与回环验证只使用自有页面。

退出开发版后运行 `make package-dev`，在 `.build/Packages/` 生成并校验通用开发包。在仓库根目录运行 `bash Tests/CheckDevPackage.sh` 可复查，也可传入解开后的 Artifact 目录。[构建流程](.github/workflows/build.yml)支持手动运行和推送到 `main` 时构建。涉及构建输入的 PR 只验证打包。没有自动创建 GitHub Release 或自动更新。

[原生验证基线](docs/sites.md) · [回环和性能对照](docs/verification.md)

## 参与开发

以 `main` 为基线，用独立分支发起 Pull Request。界面反馈请使用预览中的虚构对话，注明系统版本、窗口宽度和还原步骤。请勿上传真实聊天、账号、Cookie、数据库或包含这些信息的截图和日志。

Inkmole 的代码和文档采用 [MIT 许可](LICENSE)。界面中的第三方名称与[标志](docs/naming.md)用于识别服务。这个独立项目没有获得各站官方背书。开源不改变各站的[接入与授权边界](docs/sites.md)。
