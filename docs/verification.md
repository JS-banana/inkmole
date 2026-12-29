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

界面入口分别为普通 `make preview`、合成空间切换 `make preview-accounts` 和已选三份答案的最小窗口 `make preview-compact`，以及长会话 `make preview-long`。入口共用预览包，不在同一实例上切换启动参数。合成截图用 `make snapshots`。性能检查 `make measure-history` 另建临时库，运行时避免其他重负载，方法与限制见[验收](acceptance.md)。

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
