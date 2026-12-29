# 本机回归与性能对照

真实站点的进度与结论单列在[官网实测](sites.md)。原生产品新增同题投递回环，具体边界与计数见[独立版验收](acceptance.md)。

**实验结论**　受控实验支持以 Swift + WKWebView 继续原生路线。受控页面下已能区分账号环境、观察请求原文和读取渲染内容。尚无证据证明通用的响应正文访问，也没有证据要求生产版必须引入 Rust。新窗口另有[非持久 WKWebView 视口样本](workspace/README.md)，不能替代这些回环。当前进度见[实施路线](plan.md)。

## 复现

2026-12-26，在 arm64 Mac、macOS 27.2、WebKit 22625.2.8.11.9、Xcode 27.3 / SDK 27.3、Swift 6.4.4、rustc 1.100.1 上验证。使用系统 Python 3.9.6 和 LibreSSL 3.3.6。编译目标为 macOS 15.4，未在最低版本运行。

```sh
make verify
make verify SWIFT_FLAGS=-O
```

从项目根执行，保留终端输出。需要可运行 AppKit 的图形会话。使用本机测试包签名，不安装到“应用程序”。如遇错误，先查看第一条失败断言和进程退出码，正常退出应能看到两个临时环境均已移除。脚本生成的私钥、证书与端口文件按次销毁，系统钥匙串不变。合成页面截图保留在 `.build/visible-answer.png`。

## 覆盖范围

| 验证 | 本机观察 | 结论的边界 |
| --- | --- | --- |
| 环境隔离 | 两个随机标识访问相同来源，写入同名不同值的 Cookie 和 localStorage。换进程后两组值仍正确，最后按标识移除并复查 | 未验证真实账号、OAuth、睡眠唤醒 |
| 代理分流 | 两个非持久数据环境请求同一 `amberkeeper.invalid` 地址，禁止回退，各自收到指定回环端口返回的标识 | 自有服务终止请求，无外部转发。未验证真实代理隧道或 IP 归属 |
| 请求体 | Web 扩展经原生消息提供 JSON POST。与发送的 UTF-8 内容逐字节比对，网页还校验独立服务端回显。HTTP 例 53 字节，HTTPS 例 59 字节，包含中文、换行、缩进和引号 | 测试页面为 fetch + 小型 JSON。未覆盖文件、WebSocket、二进制或各站自有协议 |
| 流式回答 | 页面在至少两次读取中收到 SSE 回显、独立的服务端回答和终止标记。隔离脚本独立读取渲染节点，对比正文和完成状态 | 完成事件来自自有页面。实际站点需要另证如何辨认页面生成结束及部分回答 |
| 响应事件 | 按请求 ID 关联到 200。观测到的 `onResponseStarted` 和 `onCompleted` 只有 URL、状态、时间、标签页、文档、框架、类型及缓存等元数据 | 这两个事件没有直接给出响应正文。不能据此推断所有 WebKit 接口都不支持某项能力 |
| 并发 | 三个真实 WebView 同时提交，其中两个访问相同 HTTPS 来源。每个视图只有自己的请求和完成事件 | 各自使用独立扩展控制器，无真实模型调度 |
| 同题三路 | 使用同一份批次和原文，对照三个独立接收端。第三路停止，单独重试后只向第二路追问，请求次数依次为 1、2、2 | 调度器来自应用，站点枚举在这里仅作槽位标签。请求严格限制在三个本机网页，不验证真实官网提交权限、费用或幂等 |
| 中断与导航 | 读到首段回显后、回答到达前中断，随后同文重新提交，两个请求体有不同的业务 ID。再在页面等待期间确认扩展已观察到请求原文，导航至新文档并再次发送 | 仅检查页面状态和进程内观察结果。未证明服务端中止、应用落库、单页路由和旧快照合并正确 |
| 授权 | 撤销站点权限后发一条，再恢复并发送对照消息。新增的请求、响应开始、完成事件只对应恢复后的对照 | 撤权只约束 Web 扩展。测试宿主仍可读合成 DOM，产品关闭保存必须同时控制所有写入路径 |

验证只处理本机自有内容。HTTPS 源使用一次性证书，宿主仅对本次回环主机、端口和证书执行信任验证。WebKit 的扩展权限支持独立于代理配置的请求事件。相关公开接口见 [Web 扩展控制器](https://developer.apple.com/documentation/webkit/wkwebextensioncontroller)、[Safari 18.4 修复记录](https://developer.apple.com/documentation/safari-release-notes/safari-18_4-release-notes) 与 [WebKit 代理配置](https://developer.apple.com/documentation/webkit/wkwebsitedatastore/proxyconfigurations-cdc1)。

## 当前应用的隔离检查

`make check-isolation` 运行合成账号、空间、网页文档、代次、复制与旧库打开保护的快速子集。`make test` 才包含完整的旧记录、损坏样本、多语言检索与网页回归。两者均不访问真实官网。另有 `make check-brand` 逐进程切换语言检查名称和资源。实际回环仍单独使用本页的 `make verify` 命令。重新编译同一测试包前先等上一条命令退出。

窗口可用 `make preview` 查看书店合成网页，`make preview-first` 查看首次选站，`make preview-small` 查看窄窗，`make preview-pair` 查看双网页，`make preview-library` 查看合成记录管理，`make preview-recap` 查看回顾，`make preview-reader` 查看阅读器基线，`make preview-study` 验证 60 段会话的[离线找回任务](workspace/README.md)。另有合成空间切换 `make preview-accounts` 和已选三份答案的最小窗口 `make preview-compact`，以及长会话 `make preview-long`。入口共用预览包，不在同一实例上切换启动参数。合成截图用 `make snapshots`。性能检查 `make measure-history` 另建临时库，运行时避免其他重负载，方法与限制见[验收](acceptance.md)。

### 预格式文字的核对

`make test` 和 `make test SWIFT_FLAGS=-O` 中的[网页断言](../Tests/LiveChecks.swift)分别验证三站合成页面。通过在隔离的测试文档内模拟外层布局换行，检查它不会被视为正文。去掉真实的前导空格、在正文旁增加文字或隐藏整个正文都必须核对失败。原始样本失败时只报告字段计数和是否相等，不打印消息内容。

### 可重复的原生窗口检查

`make preview preview-small preview-reader preview-first preview-pair preview-accounts preview-library preview-recap preview-compact preview-long preview-study CHECK_WINDOW=1` 只运行预览包，逐个创建 AppKit 窗口并在检查后退出。实际交互仍用不带该参数的预览。不要和同一预览包的其他命令并行运行。[WindowReview](../Preview/WindowReview.swift)根据页面与原生视图尺寸确认挂载、隐藏、恢复和选区，在书店页外不会调用脚本。不发送系统键盘事件，不采集桌面或登录数据。不能据此宣称测试过真人操作、系统输入法或真实网络。

`make measure-history` 的 FEED 项从已打开的原句柄开始，分别计首次同步调用、完整快照和连续 30 次无变化刷新。1 ms 采样的最大间隔含线程调度，只估计主执行器让出机会。SQL、投影、位图和查询是不同测量，不能相加当作冷启动。

### 隐藏页面驻留

`make check-residence` 独立运行 Tests 包的[驻留检查](../Tests/BookshopChecks.swift)，默认 120 秒，也可指定 `RESIDENCE_SECONDS`，范围 5 到 3600 秒。不打开交互预览或真实官网。三个非持久网页挂载在不可见的 AppKit 窗口，ChatGPT 和 Claude 处于后台，DeepSeek 仅浏览。静置期间测试本身不读取网页。结束后立即切页提交三条虚构文字，核对原页面身份、已有记录顺序和三种不同的保存结果。不代表跨系统睡眠恢复、真实登录、长期备份或断电测试。

### 工作台负载

退出预览后运行 `make measure-workspace`。默认每个组合一轮、空闲 15 秒。用 `make measure-workspace WORKSPACE_SECONDS=15 WORKSPACE_RUNS=3` 交替检查两种保存状态。测量期间不要并行启动其他构建或预览。它使用[预览专用测量代码](../Preview/WorkspaceMeasure.swift)和[本机采样脚本](../Validation/Workspace/measure.py)，不访问开发库或真实官网。

| 项目 | 口径 |
| --- | --- |
| 首个可输入时刻 | 每个场景重新启动进程，从发起启动到 1190 × 780 pt 窗口中首个本机页面达到预期尺寸、文档载入并通过输入复写与还原。只测 DOM 可写性，不代表输入法、用户击键或真实网站等待 |
| 场景组成 | 单页为 ChatGPT。三站驻留依次访问三页后返回第一站。并排为 ChatGPT 与 Claude。查找停在右侧 Claude 第 2 轮。关闭保存组全部停存，示例组依次为问答文字、仅提问、不保存 |
| 切换与检索 | 三站驻留后切换 30 次，检查原输入节点、可见性、尺寸和可写性。查找组交替查两个词共 30 次，只有 14 轮，另用 `make measure-history` 测大库 |
| 绘制 | 在已挂载窗口做五次原生内容区 1× 位图和可见 WebKit 快照，中位数分别报告。双页依次取两份网页快照。不能当作 GPU 实际上屏帧耗时 |
| 空闲 | 绘制后等 3 秒再取样。CPU 按单核 100% 计，RSS 单位 MiB。只比较本次预览及其启动后出现、两次采样都存在且退出后消失的 WebKit 辅助进程，无法核实时不报合计。进程归属是差量估计，RSS 可能重复计算共享页。轮询频率为当前全部网页观察合计。空闲区间与约定相差超过 0.75 秒，或整次系统时间与单调时间相差超过 1 秒时标为 DISCARD，最多重试两次 |
| 闲置后提交 | 在空闲计时结束后只向同一非持久书店页提交虚构内容。三站组先回到一份之前隐藏的网页。关闭保存的页面应没有观察器，本机条数不变。开启的页面核对原文、会话归属和部分或完成状态。resumeCapture 是本组最慢一站的提问可见等待，未计入空闲 CPU |

[连续任务](../Tests/BookshopChecks.swift)在同一份书店资料上串起输入选区、跨站查询、并排、生成与暂停、回顾、选用、移除、导出、恢复及锁定。实际可见结果与仍需真人的步骤见[验收](acceptance.md)。

## 可选的 Electron 对照

本机已有 Electron 二进制时，传入其绝对路径。测量不依赖旧应用、账号或数据。运行时关闭其他自动化测量，避免干扰辅助进程归属。

```sh
make build SWIFT_FLAGS=-O
/usr/bin/python3 Validation/Comparison/compare.py "$ELECTRON_BINARY"
```

将环境变量 `ELECTRON_BINARY` 指向 Electron 的可执行文件。每次命令跑一轮，测量时两个引擎均设置 450 × 420 的后台视图。本机使用 Electron 42.5.0，每种场景按 Swift、Electron 顺序各跑三次。下表为中位数。就绪时间从创建进程到所有合成页面通过 JavaScript 可用检查，零页仅衡量宿主就绪。RSS 取就绪一秒后，包含主进程和可归属的辅助进程。

| 页面数 | Swift 就绪 ms | Electron 就绪 ms | Swift 估算 RSS MiB | Electron 估算 RSS MiB |
| ---: | ---: | ---: | ---: | ---: |
| 0 | 214 | 320 | 56.6 | 204.7 |
| 1 | 505 | 529 | 136.2 | 317.9 |
| 3 | 538 | 503 | 202.0 | 489.6 |
| 5 | 683 | 567 | 266.8 | 662.1 |

五页时 WebKit 的 RSS 合计较小，全部页面就绪较慢。WebKit 的辅助进程通过运行前后进程差量估算，Electron 按子进程树归属。RSS 会重复统计共享页，无法归属时报告 `n/a`。Electron 启动时出现 macOS 沙箱扩展授权警告，未关闭沙箱，页面检查和退出码均正常。

此试验没有加载 AI 官网、扩展、浏览器代理或工作台界面，也未测量持续生成时的 CPU、物理内存占用、长时间空闲和恢复。不可据此承诺正式产品节省多少内存。
