import Foundation

/// Deterministic local-only set for the voluntary retrieval task. No telemetry,
/// input capture, website factory, stored files, dates, or real account identifiers.
enum SearchStudy {
    private struct Topic {
        let title: String
        let detail: String
        let short: String

        init(_ title: String, _ detail: String, _ short: String) {
            self.title = title
            self.detail = detail
            self.short = short
        }
    }

    private static let topics = [
        Topic("河边散步", "从渡口到石桥，沿着能看见水的那一侧走。", "石桥下见。"),
        Topic("家庭相册", "先翻那本蓝色的相册，把还有人认得的背影圈出来。", "从蓝相册开始。"),
        Topic("生日晚餐", "把靠窗的位置留给外婆，桌子中间放一小碟桂花。", "窗边给外婆。"),
        Topic("山间露营", "下午三点前到松林，在山风变凉之前把帐篷撑好。", "三点到松林。"),
        Topic("旧家具修复", "旧木桌有一道浅划痕，先留着，看看它和书架放在一起的样子。", "留住那道划痕。"),
        Topic("天台花园", "把香草挪到早上能晒到太阳的墙边，旁边留一条小路。", "香草靠东墙。"),
        Topic("车站接人", "约在北出口的钟下面，远远就能看见穿红外套的人。", "北口钟下见。"),
        Topic("周末书店", "把旧木桌移到窗边。周六下午，每人带一本读完的书来交换。", "把光留给翻书的人。"),
        Topic("雨天看展", "沿着长廊进馆，把最后半小时留给楼上的版画。", "楼上看版画。"),
        Topic("搬家清单", "先量旧木桌的宽度，再量电梯口，最后决定从哪边进。", "先量电梯口。"),
        Topic("码头速写", "等渡轮靠岸，先画水面上的倒影，等人走近了再画背影。", "先画倒影。"),
        Topic("整理旧信", "同一个地址的信放在一起，留着信封上的手写日期。", "信封也留下。")
    ]

    static func make() throws -> Workbench {
        let space = SpaceKey(id: UUID(), generation: UUID())
        let owners = Site.allCases.map { site in
            AccountProfile(key: ProfileKey(space: space, id: UUID(), site: site), dataStoreID: UUID(),
                           principal: .init(subject: UUID(), organization: nil))
        }
        var rows: [LocalTurn] = []
        for index in 0..<60 {
            // Topics recur on different services. Submission order is independent of wording.
            let topic = topics[index % topics.count]
            let variant = index / topics.count
            let profile = owners[(index + variant) % owners.count]
            let title = topic.title
            let conversation = "local-\(index)"
            let opening: String
            let reply: String
            switch variant {
            case 0:
                opening = "关于\(title)，提醒我一件容易忘的事。"
                reply = "先确认时间和地点，再给一起去的人留一份简短说明。"
            case 1:
                opening = "把\(title)的计划改成周六下午，哪一步先做？"
                reply = "最依赖日光的事先做，剩下的等到傍晚再决定。"
            case 2:
                opening = "帮我写一张关于\(title)的明信片。"
                reply = title == "周末书店" ? "门口留一盏灯，晚来的朋友也能找到我们。" : "想把那天记得最清楚的一件事写给你。"
            case 3:
                opening = "帮我写一张关于\(title)的明信片。"
                reply = topic.detail
            default:
                opening = "\(title)结束后，有哪些细节值得记下来？"
                reply = "写下后来改变主意的那一刻。"
            }
            let promptOnly = variant == 0 && index.isMultiple(of: 2)
            let partial = variant == 1 && index.isMultiple(of: 3)
            let content: [(String, String?, String)] = [
                (opening, promptOnly ? nil : reply, promptOnly ? "question" : partial ? "partial" : "complete"),
                ("再短一点。", variant == 3 ? "只写眼前最想留住的那幅画面。" : "把那一刻写下来。", "complete"),
                ("再短一点。", variant == 3 ? topic.short : "就记这一刻。", "complete")
            ]
            for (turn, message) in content.prefix(promptOnly || partial ? 1 : 3).enumerated().reversed() {
                rows.append(LocalTurn(id: String(turn), site: profile.key.site.rawValue, conversation: conversation,
                                      prompt: message.0, answer: message.1, state: message.2,
                                      origin: .account(profile.key, .standard)))
            }
        }
        let library = try AccountLibrary(profiles: owners, sample: rows)
        try library.unlock(space, selecting: owners.map(\.key))
        return Workbench(isolated: library)
    }
}
