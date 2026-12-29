# Inkmole · 品牌与站点标志

**唯一产品名为 Inkmole。** 中文与英文界面均使用这一写法，首字母大写，连写，不另取中文名。菜单动作和模式说明随语言本地化，如「关于 Inkmole」「退出 Inkmole」「离线阅读」。开发、预览、测试、验证是构建渠道，保留渠道标识以区分窗口和应用包。

**设计已定，原生应用仍待更新。** 06E 应用图标已接入四种构建。现有中文显示名和站点占位图形仍留在原生代码中，实施顺序见[路线图](plan.md)。

## 应用图标 · 06E 睁眼抱纸条

<a href="images/identity/mole/paper.png"><img src="images/identity/mole/paper.png" alt="Inkmole · 06E 睁眼抱纸条" width="224"></a>

[选定原图](images/identity/mole/paper.png)为 1254 × 1254 透明背景 PNG。薄荷绿底，鼹鼠睁眼望向左上方，戴黄铜矿灯，双爪抱着奶白色对话纸条，右上角有橙色书签。纸面保持空白。纸条指向原对话，书签呼应「精选」。

[构建与预览验收](acceptance.md)记录已验证的范围。仓库根目录的[旧开发图标](../logo.png)、历史正脸图、单色稿和其他变体只用于追溯。无需再选名、选图或重新绘制。

唯一输入为 `docs/images/identity/mole/paper.png`，SHA-256 为 `e22f8889e048df389e9fd1a184b9562d2f4244394cebef1de09306ee4f2b4656`。[App/Brand](../App/Brand) 管理缩放、打包和本地化。运行 `make icons`，由系统 sips 分别从原图等比缩放至 16、32、128、256、512 pt 的 1× 和 2×，iconutil 合成 `.build/Brand/Inkmole.icns`。不裁剪、改色或添加圆角。应用只带该图标，不带探索目录或副本。用 `make snapshots` 复核[小尺寸](images/icons.png)和[侧栏](images/reader-small.png)。

## 站点标志 · 组合式切换

[![站点标志明暗对照，右列为定稿的组合式切换](images/workspace/marks.png)](images/workspace/marks.png)

采用右列「组合」。三个标志共享一块底板，只有当前站点的按钮浮起，底部短线辅助标示选中。未选项直接显示原标。明暗外观均保留各站的原色与轮廓，选中效果放在按钮上，不改绘图形。图标按钮保留对应站点名称供悬停和辅助功能读取。

| 站点 | 样机素材 | 视觉识别 |
| --- | --- | --- |
| ChatGPT | [chatgpt.svg](workspace/assets/chatgpt.svg) | 单色结形，沿用原文件的 `currentColor` 适应明暗背景 |
| Claude | [claude.png](workspace/assets/claude.png) | 橙色放射形 |
| DeepSeek | [deepseek.png](workspace/assets/deepseek.png) | 蓝色鲸鱼 |

这些素材用于离线样机与后续原生接入。当前 [ServiceMark 和 SiteLabel](../App/UI/Palette.swift) 仍用对话气泡、太阳和波浪等系统符号。实施时统一核对站点切换、记录来源、阅读和对比中的标志。组合底板只用于切换，正文中的来源标志不带选中效果。官网内部保留各站自身的导航与标识。

## 原生显示名迁移

下表记录现有构建。中文列为待替换的旧文案，包文件名保持原样。

| 渠道 | 现有中文显示（待替换） | 英文显示与包名（省略 .app） |
| --- | --- | --- |
| 开发和离线阅读 | 小矿灯开发版 | Inkmole Dev |
| 合成示例 | 小矿灯预览版 | Inkmole Preview |
| 行为测试 | 小矿灯测试版 | Inkmole Tests |
| 受控回环 | 小矿灯验证版 | Inkmole Verify |

1. **资源与打包。** [英文资源](../App/Brand/en.lproj/Brand.strings)的 `product` 已为 Inkmole。[中文资源](../App/Brand/zh-Hans.lproj/Brand.strings)仍用旧名。[configure.sh](../App/Brand/configure.sh) 为简繁中文复制同一套菜单资源，并另行生成带旧名的 `InfoPlist.strings`。实施时同步更新短名与本地化的 `CFBundleName`、`CFBundleDisplayName`，不直接修改生成文件。
2. **界面与验证页。** [Brand.swift](../App/Brand/Brand.swift) 分别读取短名与渠道显示名。复核[侧栏](../App/UI/WorkbenchView.swift)、[窗口、应用菜单与关于面板](../App/Application.swift)、[合成预览](../Preview/Gallery.swift)和[回环网页](../Validation/WebKit/Chat.html)的标题及页眉。既有验收截图记录当时状态。
3. **测试。** [Tests/BrandChecks.swift](../Tests/BrandChecks.swift) 和 [Makefile](../Makefile) 的 `check-brand` 目前仍按旧中文名断言。实施时同步更新预期，使用 `make check-brand` 核对 `en`、`zh-Hans`、`zh-Hant` 三种环境下的 Inkmole、渠道、菜单与模式说明。测试须独立核对期望语言，不能再从产品名推断本地化成功。保留图标和资料库路径校验。Dev、Preview、Verify 还需单独检查实际构建资源。

## 兼容性边界

本次定稿仅涉及展示。保留仓库路径、包名、可执行名、现有 Bundle ID、签名与打包流程。开发身份 `com.amberkeeper.macos.dev`、[各站固定 WebKit UUID](../App/Browser/Site.swift)、[开发库相对路径](../App/Library/RecordStore.swift) `AmberKeeper Dev/Library/Records.sqlite`、密钥引用与数据格式标识保持不变。**不得对 AmberKeeper 全局查找替换。** 正式身份、登录分区、存储根、签名、发行与真实资料迁移均须另行确认。

## 历史探索

以下保留 2026-12-27 及此前的命名、图标和试排记录。旧名、旧定位与未采用的素材仅供追溯，后续实施以上方规范为准。

<details>
<summary>图标选择经过与早期方案</summary>

## 最后一轮对照 · 琥珀气泡与书签纸条

[![上排睁眼、下排闭眼，左列抱琥珀气泡、右列抱书签纸条](images/identity/mole/pairing.png)](images/identity/mole/pairing.png)

左上 [06](images/identity/mole/bubble.png) 和右下 [06D](images/identity/mole/note.png) 是用户点名的两张原稿。右上 [06E](images/identity/mole/paper.png) 与左下 [06F](images/identity/mole/cuddle.png) 是交换手持物件的试稿。最终选定右上角 06E。同一行比较物件，同一列比较姿势、表情和底色的组合。四版都保留空白的消息轮廓。[生成记录](images/identity/mole/prompts.md)。

## 鼹鼠带回了什么

四张新图都以 [01 的正脸](images/identity/lamp.png)和 [06 的怀抱](images/identity/mole/bubble.png)为参考，保留短绒、黄铜灯圈和圆润的前爪。当时还在比较手里的物件。

[![递回对话、琥珀藏羽、捧起原话、抱紧纸条](images/identity/mole/gestures.png)](images/identity/mole/gestures.png)

| 原图 | 动作与含义 | 在小图上看 |
| --- | --- | --- |
| [06A 递回对话](images/identity/mole/reply.png) | 直视用户，把找回的对话递过来 | 三点让气泡更容易辨认，头灯略贴近上边缘 |
| [06B 琥珀藏羽](images/identity/mole/quill.png) | 沿用 06 的侧脸和气泡，把旧标志的羽毛封进琥珀 | 羽毛缩小后像一片叶子 |
| [06C 捧起原话](images/identity/mole/gem.png) | 低头捧起一块琥珀，里面藏着引号 | 蓝底和暖光醒目，16 像素下看不清引号 |
| [06D 抱紧纸条](images/identity/mole/note.png) | 闭眼抱住一条有书签的消息，呼应精选 | 纸条最突出，表达更接近收藏 |

[明暗侧栏和缩放对照](images/identity/mole/gestures-small.png)包含 01、06 和四张新图。[生成记录](images/identity/mole/prompts.md)保留参考图及各版提示词。

## 初选对照 · 同一个名字，六种画法

[![小矿灯六款图标，按从左到右、从上到下的顺序编号](images/identity/mole/lineup.png)](images/identity/mole/lineup.png)

| 设计与原图 | 记忆点 | 缩到侧栏时的取舍 |
| --- | --- | --- |
| [01 探头 · 原稿](images/identity/lamp.png) | 探出两只前爪，灯和红鼻子上下呼应 | 亲切，爪子与眼神的细节会淡掉 |
| [02 侧脸光束](images/identity/mole/beam.png) | 黄底黑剪影，灯向右上打出一道白光 | 寻找的动作最清楚。比起正面造型，表情更少 |
| [03 深蓝矿洞](images/identity/mole/tunnel.png) | 拱形洞口把视线引到暖色头灯 | 冷暖对比鲜明。深色侧栏里外缘较弱 |
| [04 墨水逗号](images/identity/mole/comma.png) | 鼹鼠藏在逗号里，呼应墨水和还未说完的话 | 黑白轮廓醒目，也容易被看成数字 9 |
| [05 翻书](images/identity/mole/pages.png) | 头灯照着书页上标出的一行字 | 红底和书页清楚，容易让人先想到阅读器 |
| [06 抱住对话](images/identity/mole/bubble.png) | 抱住琥珀色的对话气泡 | 大图能直接联想到对话，小图里气泡尾巴不明显 |

[![同一批原生侧栏的明暗对照及 64、32、16 像素图标](images/identity/mole/at-size.png)](images/identity/mole/at-size.png)

左、右两组分别是浅色和深色。每行先看实际侧栏里 27 × 29 pt 的位置，再比较独立小图。以上为设计判断，尚无真人辨认结果。见[原生渲染记录](acceptance.md)与[五版图标的生成说明](images/identity/mole/prompts.md)。

## 01 原稿的中英文组合

[![小矿灯 Inkmole，应用图标、彩色和单色标志](images/identity/inkmole.png)](images/identity/inkmole.png)

</details>

<details>
<summary>旧双语命名的由来与文案试排</summary>

## 为什么叫小矿灯

当时的[产品方案](product.md)从找回一句话出发，试用过「AI 对话检索与精选 · 凭几个字，找回那次 AI 对话」。

> 我忘了在哪个 AI 里聊过，只记得一句话。

比如只记得「旧木桌」。在本机搜到这几个字，打开命中的那一轮，就能看到当时问的是「如果下午下雨，哪里适合停一会儿？」再读前后文，就知道雨停后要去哪里。**记得的几个字像灯照亮的一小块地方，顺着那里就能找到前后文。**

- **小矿灯**，xiǎo kuàng dēng。用日常称呼「小」加上[矿灯](https://zdic.net/hans/矿灯)。中文叫的是工具。灯指向搜索命中的位置，「小」让它听起来像一件常放手边的东西。
- **Inkmole**，拟读 INK-mole，两个音节。把 [ink](https://dictionary.cambridge.org/dictionary/english/ink) 和 [mole](https://dictionary.cambridge.org/dictionary/english/mole) 连在一起造词。英文叫的是角色。墨色对应它的毛色，也让人想到写下的字。鼹鼠钻进文字里找线索，是为产品设计的画面。
- **中英文用同一幅图建立联系。** 英文用户看到鼹鼠，中文用户看到额头的灯。琥珀色从旧图标的外壳移到光源，也呼应界面里标记精选和搜索命中的暖色。

AmberKeeper 是从旧项目沿用的开发名。按字面和旧图标理解，琥珀包着羽毛，Keeper 强调保存。新名把注意力移到下一次回来时怎样找到它。这个解释是本轮设计判断，原名的创作经过没有进一步考证。

## 在产品里怎么用

| 场合 | 简体中文 | English |
| --- | --- | --- |
| 侧栏、启动器 | 小矿灯 | Inkmole |
| 菜单 | 关于小矿灯 · 退出小矿灯 | About Inkmole · Quit Inkmole |
| 初次介绍 | 小矿灯 · AI 对话检索与精选 | Inkmole · Search and bookmark your AI chats |
| 口头试读 | 我只记得「旧木桌」，在小矿灯里一搜就找到了。 | I found that conversation in Inkmole. |

上表为不带开发渠道时的品牌写法。使用完整英文连写，避免简称 Mole。单看中文可能想到照明或挖矿，单看英文可能想到写作工具，初次介绍时要交代 AI 对话和本机已保存的范围。名字不承诺自动找回未保存的历史。

</details>

<details>
<summary>01 原稿的配套标志与早期试排</summary>

| 用途 | 文件 | 设计取舍 |
| --- | --- | --- |
| Mac 应用图标概念 | [透明背景 PNG](images/identity/lamp.png) | 1254 × 1254。头灯、深色脸和珊瑚色鼻子形成三个大色块 |
| 浅底、无底板标志 | [彩色 SVG](images/identity/inkmole.svg) | 独立绘制，保留灯、鼻子与露出的前爪 |
| 小尺寸、单色或反白 | [单色 SVG](images/identity/lamp.svg) | 简化成一个轮廓，用留白表现灯、眼睛和鼻子 |

在[窄窗口](images/identity/sidebar.png)和[深色阅读页](images/identity/sidebar-dark.png)里试了 27 × 29 pt 侧栏。再看下图左列，16 像素时仍能看出灯与鼻子，眼神和爪子已经很弱。建议小尺寸优先用单色标志。均为合成样本的[渲染检查](acceptance.md)，未测真实 Dock 和菜单栏，也未做真人辨认测试。[彩色应用图标生成记录](images/identity/prompts.md)。

[![明暗背景、窄侧栏模拟、64 / 32 / 16 像素彩色图标和 32 / 16 像素单色标志](images/identity/sizes.png)](images/identity/sizes.png)

</details>

<details>
<summary>历史命名方案与当时的公开初筛</summary>

## 怎么选到这组

上轮的「衔句 Tuckbird」与「上回 Turnloft」都没打动用户，本轮撤下。用户希望先看差异大的成品方向，中英文都要自然，可以独立命名。按三个问题依次判断。

1. 看过一次，能否说出名字，在启动器里找到它？
2. 能否让经常换 AI 服务的人想起「凭一点线索找到原对话」？日后加入比较和复用，名字是否仍然合适？
3. 放进 Mac 侧栏还能认出什么？与同类工具的名称会不会混淆？

[ChatStore](https://apps.apple.com/us/app/chatstore/id6760637238?mt=12)、[Threadback](https://threadback.dev/zh) 和 [Folderloom](https://folderloom.app/zh-cn) 已从聊天存储、找回会话和文件夹切入。这里试了角色、动作和抽象符号三个方向，用副标题说明产品类别。

[![三套图标和名称对照，左侧为选中方向](images/identity/comparison.png)](images/identity/comparison.png)

| 方案与构造 | 容易记住的地方 | 容易误解的地方 |
| --- | --- | --- |
| **A 小矿灯 / Inkmole** · 用户选中 | 「戴灯的那只鼹鼠」能同时提示中英文名字，缩小仍有头灯 | 需要副标题解释用途。英文 mole 也有内线之义，需留意隐私联想 |
| B [打捞](https://zdic.net/hans/打捞) / Pluckline · dǎ lāo / PLUCK-line。现成动词与 [pluck](https://dictionary.cambridge.org/dictionary/english/pluck) + line 组合 | [磁铁捞起一个逗号](images/identity/magnet.png)，从一句话继续聊，动作最直接 | 像数据恢复工具。小图的逗号容易看成圆点。可能听成 Plug Line |
| C 沿光 / Litcue · yán guāng / LIT-cue。沿着光走，英文用 lit + [cue](https://dictionary.cambridge.org/dictionary/english/cue) 组合 | [光弧缺口的亮点](images/identity/arc.png)标出上次停下的位置，[单色](images/identity/arc.svg)最简单 | 容易像进度指示，中文听成「言光」，英文可能写成 Lit Q |

### 公开名称初筛

2026-12-27 · 先看中国大陆与美国的软件场景，补查部分跨区页面。查询完整词、分写、近音和同类应用。下表数字是 [Apple 搜索接口](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/iTuneSearchAPI/Searching.html) 当次返回条数，每项上限 50。英文依次为美国区和中国区，中文只查中国区。

| 名称 | Mac 应用 | 移动应用 | 初筛判断和主要干扰 |
| --- | --- | --- | --- |
| 小矿灯 / Inkmole | 0 · 45/0 | 1 · 38/0 | **完整词暂未见明显同类阻断。** [Mole 对话笔记](https://apps.apple.com/my/app/mole-notes-ai-threads/id6805019030)和 [Mole for Mac](https://github.com/tw93/Mole-App) 已使用核心词。注意分写 Ink Mole 和近音 [InkMall](https://cn.inkmall.vip/download/) |
| 打捞 / Pluckline | 0 · 0/0 | 43 · 9/0 | **中文拥挤。** 标题包含「打捞」的有[游戏](https://apps.apple.com/cn/app/id6843718356)，[已读未完](https://apps.apple.com/cn/app/id6744922727)也用它描述回顾笔记。英文完整词未见同类阻断，已有 [Pluck 文字提取](https://apps.apple.com/us/app/pluck-copy-any-text-you-see/id6823632660?mt=12) |
| 沿光 / Litcue | 29 · 0/0 | 45 · 7/0 | **近音拥挤。** [言光](https://apps.apple.com/tw/app/id6806781653)同音，有阅读检索功能。[LightCue](https://apps.apple.com/us/app/lightcue-film-light-meter/id6771200881?platform=mac)用于测光，英文完整词未见同类阻断 |

- 忽略空格、连字符和英文大小写核对标题。上述 Mac 结果中未发现包含各自候选的标题。GitHub 以六个中英文名分别查 `in:name`，每项前 10 条均无返回。未验证商店预留、账号或社交平台。
- 注册局 RDAP 返回 [inkmole.com](https://rdap.verisign.com/com/v1/domain/inkmole.com) 和 [litcue.com](https://rdap.verisign.com/com/v1/domain/litcue.com) 的注册对象。[inkmole.app](https://pubapi.registry.google/rdap/domain/inkmole.app)、[pluckline.com](https://rdap.verisign.com/com/v1/domain/pluckline.com)、[pluckline.app](https://pubapi.registry.google/rdap/domain/pluckline.app)、[litcue.app](https://pubapi.registry.google/rdap/domain/litcue.app) 当时返回 404。能否购买、是否保留和价格仍未知。
- **三组商标权利均未知。** 在 [USPTO](https://tmsearch.uspto.gov/) 的 Wordmark 分别输入三个英文连写词，均显示无结果。未完成中文商标库、国际注册、近似读音、图形、实际商品服务和在先使用核查。投入发布前按发行地和主体做[近似检索](https://www.uspto.gov/trademarks/search/comprehensive-clearance-search-similar-trademarks)和专业复核。未申请商标、购域名、创建远端或变更发行配置。

**下一步验证**　先只念一次名字，让中英文使用者分别拼写。再单独看 16 像素标志，最后加上副标题看能否说清用途，隔天回忆一次。记录「矿灯是否像挖矿工具」「会不会漏写 Ink」「会不会误以为能恢复未保存内容」。这些问题还没有真人结果。

<details>
<summary>本轮发散与淘汰记录</summary>

四个方向各自尝试中文和英文，以下读法仅用于试读。普通字词的新组合只代表设计联想。淘汰词未逐个做商标排查。

| 方向 | 备选及拟读法 | 构造和取舍 |
| --- | --- | --- |
| 找线索的角色 | 小矿灯、Inkmole、墨团 mò tuán、墨探 mò tàn、煤球 méi qiú | 前两项入选。墨团和墨探是形象与动作组合，有[墨团习惯](https://apps.apple.com/cn/app/id6788409678)和[墨探](https://apps.apple.com/cn/app/id6771798134)。煤球是现成词，煤炭联想强 |
| 从深处取回 | 打捞、Pluckline、Diploop DIP-loop、Linelift LINE-lift、Dipline DIP-line | 前两项进入对照。后三个为英文组合。Diploop 近音 [DeepLoop](https://apps.apple.com/us/app/deeploop/id6760870919)，另有 [Linelift](https://apps.apple.com/cl/app/linelift/id6810466403) 和 [Dipline](https://apps.apple.com/sa/app/dipline-photo-finish-timer/id6846728694)。[单色磁铁](images/identity/magnet.svg)保留作对照 |
| 循光定位 | 沿光、Litcue、Rimlit RIM-lit、Glimarc GLIM-arc、弧光 hú guāng、循光 xún guāng | 前两项进入对照。Rimlit 已有[屏幕边缘通知应用](https://github.com/adityam23/rimlit)和[组件库](https://github.com/rimlit/rimlit)。Glimarc 取 glimmer 前半和 arc，近音 [Glimark](https://apps.apple.com/ca/app/glimark-x-ray-research/id6847384700)。另有[弧光](https://apps.apple.com/cn/app/id6447720151)和[循光](https://apps.apple.com/tw/app/id6817375364) |
| 牵出上下文 | 线头 xiàn tóu、线轴 xiàn zhóu、落针 luò zhēn、Reelmark REEL-mark | 两个日常名词、唱针落下的动作、英文组合。已有[线头小记](https://apps.apple.com/cn/app/id6785838247)和收藏工具 [Reelmark](https://apps.apple.com/us/app/reelmark-bookmark-for-reels/id6758064805)。线轴像耗材管理，落针像唱片播放器 |

</details>

<details>
<summary>上轮参考 · 衔句与上回均已撤下</summary>

### 上轮方向　衔句 Tuckbird

- **写法**　中文产品名「衔句」，英文产品名 Tuckbird。菜单「关于衔句」「退出衔句」，英文窗口「Tuckbird」，商店「衔句 · AI 对话检索与精选」。口头试读「那段解释我留在衔句里了」。
- **读法**　xián jù，英文预期 TUCK-bird，两个音节。英文可能被分写为 Tuck Bird，中文听写容易变成“闲句”或“闲聚”。“衔”首次书写有门槛。
- **来源**　中英平行创作。中文取[衔](https://zdic.net/hans/衔)的“含住”与衔接的联想，配“一句”。英文用 tuck 与 bird 新造，借 [tuck away](https://dictionary.cambridge.org/dictionary/english/tuck-away) 收好的含义。小鸟衔回一句原话是赋予品牌的意象，没有把它说成现成英文词或典故。
- **得失**　把保存和继续联系起来。现有羽毛有延续性，愿景也不限于问答。英文单独看像轻巧的收藏工具，首次接触需要副标题。“句”有只存摘录的误读风险，试读时要检查这一点。
- **初筛**　同类软件范围内暂未见明显阻断。已有 [Tuck Bird 署名](https://tuckbird.wordpress.com/author/tuckbird/)，不可宣称独有。英文同名商标初查有限，中文与近似权利仍未知。

### 上轮方向　上回 Turnloft

- **写法**　「上回 · 找到之前的 AI 对话」，英文「Turnloft」。试读「打开上回，接着昨天的思路往下做」。
- **读法**　shàng huí，英文预期 TURN-loft。口述可能被听成 turn left 或 Tern Loft。中文同“上回”的日常用法，记忆容易，搜索区分度弱。
- **来源**　[上回](https://zdic.net/hant/上回)是已有中文词。英文用对话的一轮 turn 和 [loft](https://dictionary.cambridge.org/dictionary/english/loft) 新造，借可回访的小阁楼想象；两者为平行名，不是逐字翻译。
- **得失**　最直接表达“上次聊到哪里”，口语传播比衔句轻松。视觉意象较弱，不如首选能连接羽毛和精选。与[上回何時](https://apps.apple.com/hk/app/id6829606817)等工具存在近名干扰。中文检索环境拥挤，英文同类范围暂无明显阻断，权利仍未知。

| 判断场景 | 衔句 | 上回 |
| --- | --- | --- |
| 同事口头推荐后输入 | 需解释“衔接的衔” | 听写自然，搜索结果容易混入日常语句 |
| 先看到名字再猜用途 | 摘录、收藏，需补一句能回到原对话 | 更像历史和提醒工具，需补 AI 对话这一类别 |
| 加入对比、采纳、跨设备之后 | 可沿用“把选中的内容带回来” | 对回看贴切，对新任务的表达偏弱 |

### 上轮初筛证据与边界

| 检查面 | 实际动作 | 可得结论 |
| --- | --- | --- |
| 网页与近名 | 精确词、分写、连字符、常见错听及中文同音。检索 Tuckbird、Tuck Bird、Tugbird、Tuckberd、Turnloft、Turn Loft、Ternloft、Turnleft、衔句、闲句、闲聚、上回等 | 本轮撞名以本页的已列来源为证。没有验证所有语种、地区、在先使用或社交账号 |
| [Apple 搜索接口](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/iTuneSearchAPI/Searching.html) | `entity=macSoftware`、`limit=50`，Tuckbird 美/中返回 5/0，Turnloft 0/0，衔句与上回在中国区返回 36/27 条。逐条按标题忽略空格、连字符与英文大小写筛选 | 这些返回项中均未发现包含对应候选的标题。接口结果与 App Store Connect 名称预留分开 |
| GitHub | 连接器按四个候选执行 `in:name`，每项前 10 条均未返回仓库 | 仅代表该检索面，无法确认目标组织下的可用性。新仓库目前无需改名 |
| 域名 | 注册局 RDAP 对 [tuckbird.com](https://rdap.verisign.com/com/v1/domain/tuckbird.com) 与 [turnloft.com](https://rdap.verisign.com/com/v1/domain/turnloft.com) 均返回域名对象。[tuckbird.app](https://pubapi.registry.google/rdap/domain/tuckbird.app) 和 [turnloft.app](https://pubapi.registry.google/rdap/domain/turnloft.app) 查询当时返回 404 | 两个 .com 已有注册记录。404 不等于可以购买，保留词、溢价、实时可注册性尚未查清 |
| 商标 | [USPTO](https://tmsearch.uspto.gov/) 的 Wordmark 入口分别输入两个完整英文连写词，页面均显示无结果。中文只核到[中国商标网查询说明](https://sbj.cnipa.gov.cn/sbj/sbcx/)，[WIPO](https://branddb.wipo.int/) 没有取得可验证候选清单 | **整体状态未知。** 近音、拆词、图形、权利人、其他司法辖区、类似商品与在先使用未完成。不是法律意见 |

### 上轮发散与淘汰记录

以下是工作草案，未逐项做商标排查。英文读法是预期口述，非词源声明。标为“组合”的均为用已有普通字词创作的组合，不代表已有单词。

| 方向 | 候选及拟读法 | 构造与判断 |
| --- | --- | --- |
| 接着讨论 | 上回 shàng huí | 现成词，口语明确，上轮备选 |
| 接着讨论 | 有下文 yǒu xià wén | 短语，亲切但容易像内容媒体 |
| 接着讨论 | 续页 xù yè | 组合，像续写工具，已有含该词的[科技企业线索](https://www.qichaxun.com/qiye/55a8ebbc1da44c6eb18ccf2e10e228) |
| 接着讨论 | TurnCue TURN-cue | 组合，侧重提示下一步，已有[同名开发工具](https://github.com/xuhuawork/turncue) |
| 从一句话找回 | 衔句 xián jù | 组合，上轮首选，听写风险要测 |
| 从一句话找回 | 拾问 shí wèn | 组合，输入优先但听成“十问”过于常见 |
| 从一句话找回 | 问过 wèn guo | 动词短语，听懂容易，无法有效检索品牌 |
| 从一句话找回 | Keptline KEPT-line | 组合，已有[同名通信产品](https://keptline.app/) |
| 书页与收藏 | 问匣 wèn xiá | 组合，已有同类产品，排除 |
| 书页与收藏 | 回笺 huí jiān | 组合，已有[同名应用](https://apps.apple.com/jp/app/id6795117778) |
| 书页与收藏 | Foldmark FOLD-mark | 组合，已有保存 AI 回答的同名产品，排除 |
| 书页与收藏 | Pagekin PAGE-kin | 组合，已有[AI 写作工具](https://github.com/EthanYoQ/Pagekin) |
| 羽毛与携带 | Tuckbird TUCK-bird | 组合，衔回并收好，上轮首选 |
| 羽毛与携带 | Marginbird MAR-gin-bird | 组合，有[同名宣传作品线索](https://playfold.wizzolabs.net/creator/mikejchaves)，也靠近 MarginNote |
| 羽毛与携带 | Quillturn QUILL-turn | 组合，已有[同名应用](https://apps.apple.com/au/app/quillturn/id6828118066) |
| 羽毛与携带 | LeafCue LEAF-cue | 组合，已有[同名应用](https://apps.apple.com/gb/app/leafcue-plant-care-tracker/id6778321045) |
| 并置与选择 | 对页 duì yè | 排版用语，比较很直观，容易局限于分屏 |
| 并置与选择 | Sidebind SIDE-bind | 组合，联想到装订，口述时与 Sideband 混淆 |
| 并置与选择 | Pairleaf PAIR-leaf | 组合，已有[相邻 PDF 阅读工具](https://github.com/AuroraSxh/Folio-pdfreader) |
| 并置与选择 | CueLeaf CUE-leaf | 组合，已有[高亮转卡片工具](https://www.cueleaf.com/) |
| 私人空间 | Turnloft TURN-loft | 组合，把先前的轮次收在一个地方，上轮备选 |
| 私人空间 | TurnNest TURN-nest | 组合，已有[同名产品](https://www.turnnest.com/) |
| 私人空间 | Inkwharf INK-wharf | 组合，已有[同名书店服务](https://www.inkwharf.com/) |
| 私人空间 | Threadloft THREAD-loft | 组合，既有[纺织品牌](https://threadloft.in/)，偏向服装 |

</details>

</details>
