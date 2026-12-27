<p align="center"><img src="./logo.png" width="76" height="76" alt="AmberKeeper"></p>

# AmberKeeper

在 AI 官网聊天，回到本机找回自己问过的问题和当时的回答。

v2 是面向 macOS 的开发版。ChatGPT、Claude、DeepSeek 各有独立的持久登录环境。三个站点都可在启用后尝试保存官网中新发送的提问和可见回答。网页变动、提前切走、中断或复杂回答仍可能导致漏记，暂时不要把这里作为唯一副本。

## 试用

在 Mac 上安装 Xcode 26 或更新版本，运行以下命令。

```sh
make sites
```

1. 在「AmberKeeper Dev」里登录官网。退出程序或重新编译后仍使用同一份站点环境，服务端会话过期时可能需要重新登录。
2. 在目标站点勾选 **保存新问答**，等状态变为“已就绪”，再在官网输入框正常提问。各站单独开启，每次启动默认关闭。应用不自动发送。
3. 顶部会显示提问已保存、部分回答或问答已保存。点击 **本地记录** 查看。文字保存在当前用户的 `~/Library/Application Support/AmberKeeper Dev/Library/Records.sqlite`，没有额外的数据库加密。登录凭据由 WebKit 管理。
4. 想核对历史时，等回答结束后点击 **核对本页**。它只比较本页已显示的问答和同一会话的本地记录，不会补录、改写历史。长对话可能只显示其中一段。
5. 要验证离线回读，请先退出开发版，再运行 `make records`。该入口不打开官网。

这是技术验证，未作为产品发布。只保存开启后识别到的新提交。重新打开官网历史不会导入旧记录，未完成的回答保留已有片段。关闭保存不会移除旧记录。请仅在获准留存内容的站点和账号中使用。

## 验证

`make sites-build` 编译并运行离线网页与 SQLite 检查。`make verify` 另外验证自有回环源，需系统 Python 3、OpenSSL 和 Rust 1.85+。两者都不需要 AI 账号。

[官网实测与限制](docs/sites.md) · [本机测试](docs/verification.md) · [架构与路径](docs/architecture.md) · [产品目标](CONTEXT.md) · [计划](docs/plan.md) · [MIT 许可](LICENSE)
