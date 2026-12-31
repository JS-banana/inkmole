# Inkmole 实施路线与交接

**当前任务　W1–W8 已在获准范围内验收，P1.1 待自愿参与者实测。** 可用[通用开发包](../README.md#下载开发版)复核 Dev 构建。[离线找回任务](workspace/README.md)仍使用合成预览。参见[联合验收与性能](acceptance.md#native-verification)、[各段证据](acceptance.md)和[定稿](design.md)。D2 仍需分项授权。

## 下一次具体做什么

1. 在独立的 [inkmole](https://github.com/JS-banana/inkmole) 仓库核对 `git rev-parse --show-toplevel`、`git status -sb`、`git log -3 --oneline`，看现有差异和未跟踪文件。保留已有改动。用 `git worktree list`、`git remote` 和 [AGENTS.md](../AGENTS.md) 的实例检查确认现场。公开仓库采用 MIT 许可，按分支提交 PR 到 `main`。本次开仓与合入的授权不延伸到后续推送和发行。
2. 读 [AGENTS.md](../AGENTS.md)、[CONTEXT.md](../CONTEXT.md)、本页和[设计定稿](design.md)。按当前任务再进[品牌规范](naming.md)、[产品选择](product.md)、[架构](architecture.md)。先看[窗口](images/workspace/web.png)及[三站组合](images/workspace/marks.png)右列。需要交互时按[离线样机说明](workspace/README.md)重放。没有旧聊天也能执行。
3. 工程回归已闭环。下一项可由自愿参与者用 `make preview-study` 完成[离线找回任务](workspace/README.md)，检查真实输入法、VoiceOver、双页切列和回顾返回。没有参与者时不代填成绩。并行保留 P0.4 的渠道确认与 D2 的分项授权，不从旧记录推定许可。
4. 每项交付一段可运行、可回退的改动。按[验证分组](#验证分组)检查，修复本段回归，在[验收](acceptance.md)补实测依据，更新本页的当前任务、状态与下一步，按需同步功能文档。持续模式下继续下一个可执行项，不停在“计划完成”或等待例行确认。若某个依赖未获准，写明阻塞和剩余工作，先推进独立任务。没有可做项再集中列明需要用户决定的事项。

## 原生工作顺序

**接手基线**　改造前开发版先显示本地记录，网页一次显示一个站点，切站复用，每站本次运行默认不保存。已有检索、精选、核对、已存回答对比及离线同题演练。开发库为既有单表，记录未关联账号。多档案只有 D1 合成样本。详见[现有实现](architecture.md)和[原生证据](acceptance.md)。

下表是实施拆分。W1–W8 按序推进。标有“合成”的交付只在隔离环境中验证，不能将样本身份、授权、日期或数据写入开发库。每项都要保留离线和旧功能的可达路径。

| 任务与状态 | 落点及交付要求 | 完成时能观察到什么 |
| --- | --- | --- |
| **W1 已验收** 英文名与标志 | 三种菜单语言共用 Inkmole。把[已选素材](workspace/assets)接入构建资源、[Palette.swift](../App/UI/Palette.swift) 和站点标签。统一搜索、阅读、对比、档案与服务切换的来源。只用本地素材 | 三语言、四渠道、关于面板、菜单、窗口与验证页一致。三站原色轮廓可辨，明暗和高对比可用，名称可由辅助功能读取。06E、四个 ID、三站 UUID、原库路径无变化。执行基础、品牌与预览组，回环页面变更还跑网页组 |
| **W2 已验收** 单行顶栏与网页 | 依赖 W1。[Application](../App/Application.swift)、[Workbench](../App/Workbench.swift)、[WorkbenchView](../App/UI/WorkbenchView.swift)、[WebsiteView](../App/UI/WebsiteView.swift) 拆开当前站、当前展示面和本机选择。接入组合式切换、书本、设置与现有返回/重载/核对。普通模式以聊天为主，站点按需打开。不放宽现有 `show` 对离线与预览的限制，单独接入隔离样本。保留缺库、只浏览、离线、示例入口 | 单页切站不重复加载、不丢任务，未授权不自动访问真实站点。合成网页可独立切换和收合站内导航。离线不建官网视图。保留键盘、对比和演练。基础、预览、网页组 |
| **W3 已验收** 一份规则与暂停 | 依赖 W2。设置列表和域名弹层读取同一状态，分开选择、有效权限和上一轮结果。对照 [BrowserTab](../App/Browser/BrowserTab.swift)、[Live](../App/Browser/Live.swift) 与 D1。开发版只在本次运行按站生效，账号场景先合成 | [U01–U02](data/scenarios.md) 四档和两入口一致。暂停立即停止观察，清空候选，保留已有片段。全局恢复不复活单独暂停、故障、旧授权或迟到结果。不改存量。基础、预览、网页与隔离组 |
| **W4 已验收** 右侧查找与本机长读 | 依赖 W2。改 `Application.search()`、`Workbench.library`、查询发布与刷新、[ReaderView](../App/UI/ReaderView.swift)。区分临时查找、记录和回原站。服务筛选不切网页。关注主线程全量重读 | [U03](data/scenarios.md) 的查找部分。宽窗右侧、窄窗临时占主区。Esc 恢复草稿焦点和选区，保留输入法选词。查同站旧话也不导航。切换前后的角色筛选、命中、长文定位和只读范围正确。基础、预览、检索、网页与隔离组 |
| **W5 已验收** 两站并排 | 依赖 W2–W4。独立表示左右站点、最后交互列、查找返回点。复用既有视图，逐列保存、核对和提示。查找时收起第二列，返回时不销毁实例。不要接入发送调度器 | U03 和 I06。两站交替产生结果、其中一站中断或暂停，另一站正常。左右切换、缩窄、收起、弹窗和回调不串站，不向任何一方传递另一站文字。基础、预览、网页与隔离组 |
| **W6 合成验收** 记录内的回顾 | 依赖 W4。使用 [TurnReference 的归属约束](../App/Library/Ownership.swift) 和合成会话做内存回顾、只看我的发言、独立后记、定位原文。串入已有精选、复制、对照和返回路径 | U04 先验原轮引用、筛选和后记。移除引用不删原话。缺答、未知时间、同文重问、换档、锁定均不误归。没有正式存储前不在开发资料中承诺可持久保存后记。基础、预览、隔离组 |
| **W7 合成验收** 数据自主权演练 | 依赖 W3、W4、W6。按[生命周期](data/lifecycle.md)在合成资料和临时目录做导出预览、分角色文件校验、废纸篓及恢复的可逆流程。正式写入与删除留到 D3–D5 | 补齐 U04 的移除与恢复。U05、L01–L03、L06–L07 分项记录。排除角色的唯一字串在文件、标题和预览里都找不到。移除后搜索、精选、对比与回顾同步失效。基础、预览、隔离组 |
| **W8 合成验收** 联合验证 | 用[任务脚本](workspace/README.md)走完整个书店场景。复查明暗、增强对比、键盘、中文输入、空态、故障和返回路径。用合成网页分别测量单站、三站驻留、双页和查找 | 按组跑全套。记录可输入等待、切站、查询、绘制、写入干扰、空闲成本与未覆盖项。无隐式外发、丢稿或越权。把合成通过、仍需真人、正式库和真实渠道的工作分别列出，转入下一可执行任务 |

## 验证分组

以 [AGENTS.md](../AGENTS.md) 的执行条件为准。下面是已有命令。涉及合成隔离时一并跑网页组。新入口需先接入 Makefile 和测试再写作可用命令。

- **基础**　涉及行为先在 [Tests](../Tests) 增补用例并接入 [Main.swift](../Tests/Main.swift)。`make test` 和 `make test SWIFT_FLAGS=-O`。测试目标未覆盖整个应用入口和预览，新增行为要核对相应目标的源码列表。按运行检查执行 `make app-build` 和 `make app-build SWIFT_FLAGS=-O`。已有实例则两次均指定 `MAC_APP=".build/Review/Inkmole Dev.app"`，先确认该路径未在运行，绝不再启动一份。
- **品牌与预览**　`make check-brand` 只运行 Tests 包。四包构建完成后用 `make check-bundles` 检查打包资源、签名与各语言显示。界面相关运行 `make snapshots`、`make preview`，实窗核对 1190 × 780、800 × 550、深浅色和键盘。[阅读器截图](../Preview/Gallery.swift)默认 1180 × 760 pt，[工作台渲染](../Preview/WorkspaceGallery.swift)使用 1190 × 780 和 800 × 550 pt。两者均不替代实窗证据。先退出自己开的上一预览再换入口。`make preview-small` 是最小网页窗口，`make preview-first` 是首次选站，`make preview-compact` 只验证已存回答对比。`make preview-pair`、`make preview-recap`、`make preview-library` 和 `make preview-study` 分别检查双页、回顾、资料演练与离线找回样本。可加 `CHECK_WINDOW=1` 运行挂载窗口自检，检查后退出。
- **网页与隔离**　`make verify`、`make verify SWIFT_FLAGS=-O`。归属、撤权、权限及并排还需 `make check-isolation`、`make preview-accounts`。用 `make check-residence` 复核三站静置后首句的归属与留存范围。仅用合成页面和自有回环。默认非持久，[既有跨进程用例](../Validation/WebKit/Profiles.swift)用两个本次生成的临时持久 UUID，结束核对两份均移除。按[隔离用例](data/scenarios.md)检查失效前后的数据。
- **检索**　`make preview-long` 和 `make measure-history`，对照[基线](acceptance.md)。区分加载、查询、渲染和页面可交互时间。另用 `make measure-workspace` 在独立预览进程中测四种场景，按[方法](verification.md)排除编译和其他预览干扰。
- **每段收尾**　核对本地链接、命令、状态、`git diff --check`、`git status -sb`、未跟踪素材与进程。失败写清复现、影响、已试办法和下一可做项。勿回滚既有工作。
- **开发包**　退出开发版后运行 `make package-dev`。从 [Actions](../.github/workflows/build.yml) 下载时解开外层包，把解压目录作为参数传给 `bash Tests/CheckDevPackage.sh` 复核。见[打包边界](architecture.md#开发版测试包)。本次授权限于测试包工作流的提交、合入与下载验收，后续推送和正式发行另行确认。

## 并行保留的数据与渠道路线

交互定稿没有放行存储、发行或真实操作。保持原开发标识、登录分区、库根、结构与现有资料。具体另行确认项见 [AGENTS.md](../AGENTS.md)。即使批准某项实验也不自动获得真实资料迁移、删除或分发许可。

| 既有项目 | 现状、依赖和放行条件 |
| --- | --- |
| P0.1–P0.2 | 已有本机检索、回原站、分站留存、精选、只读核对和已存回答对照。[三站基线](sites.md)仅支持有限样本 |
| P0.3 · D1 | I01–I07 已用内存与非持久网页验收。[内存推演](data/probe.md)只作合同参考。真实主体、清登录与 I08 未完成 |
| D2 | 平台资料已核对。独立测试签名身份、沙盒、每空间存储根、数据库合同、档案映射、加密方案与恢复材料待分项确认。未批准不换依赖、不碰钥匙串 |
| D3 | 依赖 D1、D2。确认后在隔离环境验证创建与打开、设备登记、真实档案映射、单写入者与分页，覆盖 I08、S01、S02、S05、S07。拟议的回顾与后记持久关系需单列审核 |
| D4 | 依赖 D3。版本迁移、独立备份、恢复至新空间、回滚、来源未知的存量，先做合成断点演练 S03–S06 |
| D5 | 依赖 D3、D4。正式导出、移除、废纸篓、撤销、彻底清理、退出登录和归档。按 L01–L04、L06–L07 复验。正常记录不过期、废纸篓 30 天只是建议 |
| P0.4 / P1.1 | [渠道许可](sites.md)仅有公开资料初筛。继续逐站区分登录、主体、留存、导入、代填、代发、费用与组织权限。[对比与演练](comparison.md)有合成证据，仍缺自愿真人任务验证 |
| P1.2 / P1.3 / P2 | 真实多目标发送仍依赖 D3–D5、P0.4 及两条获准渠道和 L05。检索已有分项测量，正式库再评估。附件、批量导入、主题扩展、自动整理和 AI 分析后置，按实际复用与权限决定 |

若发现错归、未授权留存、误发或未知结果重复投递，立即停止受影响的路径，先保护存量。技术决策及备选方案见[正式存储](data/storage.md)、[账号与空间](data/identity.md)、[生命周期](data/lifecycle.md)。
