<p align="center"><img src="./logo.png" width="68" height="68" alt="AmberKeeper"></p>

# AmberKeeper for Mac

用自己问过的一句话，找回散落在不同 AI 站点的回答。离线读原文，把值得留的标为精选，在原来的会话里继续。

这是独立原生项目的第一个开发版本。使用 Swift、SwiftUI、AppKit、WebKit 和系统 SQLite。**历史检索、精选和已有回答对比可以实际操作。多目标发送只提供本机演练**，不会向真实账号群发。

**接手开发**　先看[新对话起点与行动路线](docs/plan.md)，下一项是同站双档案的隔离样本。正式库、加密、迁移和账号切换还在设计阶段。AmberKeeper 为当前工作名，[品牌候选](docs/naming.md)尚未启用。目录及登录身份未改动。

![AmberKeeper 本地阅读器，合成内容](docs/images/reader.png)

## 从哪开始

| 想做的事 | 入口 |
| --- | --- |
| 看产品定位、保存策略与验证标准 | [产品选择](docs/product.md) |
| 核实已经验收的功能 | [构建、实机与性能证据](docs/acceptance.md) |
| 设计正式数据管理 | [空间与存储](docs/data/storage.md) · [账号与交互](docs/data/identity.md) · [生命周期](docs/data/lifecycle.md) |
| 复核隔离与故障 | [验收场景](docs/data/scenarios.md) · [可重放的内存示例](docs/data/probe.md) |
| 查看两个设计方向与窗口效果 | [设计记录](docs/design.md) |
| 设计同题多发、失败恢复和单路追问 | [对比协议](docs/comparison.md) |
| 了解代码、存储边界与 Rust 取舍 | [架构](docs/architecture.md) |
| 了解独立仓库的来源和独立模型意见 | [决策记录](docs/decision-log.md) |

## 在 Mac 上试用

开发目标 macOS 15.4+，需要 Xcode 26+ 且提供 Swift 6.2+。本机实测环境见[验收](docs/acceptance.md)。先从示例版体验，不需要账号。

```sh
make preview
```

- 按 ⇧⌘K，搜索“雨”，点进第 2 轮，保留一条精选。变更只在示例窗口内存中生效。
- 选择任意两条回答旁的分栏按钮，按 ⇧⌘D 并排阅读。点“回到原文”返回对应轮次。
- 在对比台点“同题演练”，选择两至三个目标，检查预览。可以只重试失败列，选用一条后单独追问，再返回比较。示例使用预写内容，改题后只返回本机接收字节数。

## 开发版与本地记录

```sh
make app
```

开发版首先打开本地记录，选择左下角的站点才会加载官网。各站独立登录，每次启动默认不保存。仅在有权使用和留存内容的场景下开启。开发版沿用验证阶段的固定身份，旧开发窗口须先退出。服务端会话过期仍可能需要重新登录。

- **只存提问**在确认官网新提交后保存输入。**提问与精选**允许在离开当前会话或发下一条前选留最新完整回答。**完整问答**也保留可确认的部分回答。
- “核对本页”只比较已显示的内容，不会导入账号全部历史。网页结构变化、极长回答、站点中断和换号仍有风险。不要把开发版当作唯一副本。
- 开发库位于 `~/Library/Application Support/AmberKeeper Dev/Library/Records.sqlite`。使用当前用户文件权限，没有额外数据库加密。登录凭据由 WebKit 管理。每站仅一个账号档案，请勿混用不同人的会话。
- 退出开发版后，`make records` 启动离线阅读入口，不加载官网。

## 验证

```sh
make test
make test SWIFT_FLAGS=-O
make app-build SWIFT_FLAGS=-O
make snapshots
make measure-history
make verify
make verify SWIFT_FLAGS=-O
```

这些检查均无需真实账号。`make snapshots` 生成合成内容预览到 `.build/Previews/`。`make measure-history` 用 1 千至 10 万轮合成记录测量内存分组与搜索。回环验证还需要 Rust 1.85+、系统 Python 3 和 OpenSSL。测试与回环验证只使用自有页面。没有发布包、自动更新或远端部署。

[原生验证基线](docs/sites.md) · [回环和性能对照](docs/verification.md) · [MIT 许可](LICENSE)
