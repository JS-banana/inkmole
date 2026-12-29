import WebKit

/// Only Preview and Tests link this fixture. Web content is seeded from constants,
/// never by sending history, search text, or a draft from the other site into a page.
enum Bookshop {
    private struct Entry {
        let site: Site
        let remote: String
        let prompt: String
        let reply: String?
        var state = "complete"
    }

    private static let examples: [Entry] = [
        .init(site: .chatGPT, remote: "postcard", prompt: "给海边的周末书店画一张开业明信片。画上灯塔和门口打盹的猫。",
              reply: "我把灯塔放在海湾对岸，给窗边的那只猫留了一块阳光。"),
        .init(site: .chatGPT, remote: "postcard", prompt: "背面只写一句。要像在邀请一位老朋友。", reply: "「这个周六，来海边翻一页吧。」"),
        .init(site: .deepSeek, remote: "opening", prompt: "周六试营业，哪些事可以延后？",
              reply: "可以先把收银和借阅分开，门口留一块写着今天推荐的黑板。", state: "partial"),
        .init(site: .deepSeek, remote: "opening", prompt: "把第二项单独展开。", reply: nil, state: "question"),
        .init(site: .claude, remote: "weekend", prompt: "家里的旧书想找个地方放，我们打算把外婆的老屋改成书店。",
              reply: "先把朝海的那间屋子腾出来，放一张能让人坐很久的长桌。"),
        .init(site: .claude, remote: "weekend", prompt: "为什么我总想只在周六开门？",
              reply: "你说过外婆家有个习惯。每到周六，大家就带一本看完的书来交换。开一天，也像是把那次聚会接下去。"),
        .init(site: .claude, remote: "weekend", prompt: "是啊，我想留下的是大家每周见一面的理由。",
              reply: "那就从一张长桌开始吧。新书慢慢添，老朋友照旧来。", state: "kept"),
        .init(site: .chatGPT, remote: "name", prompt: "外婆的老屋靠海。想取一个和时间有关的书店名字。", reply: "潮汐书屋。潮水有自己的时间表，人和书也一样。", state: "kept"),
        .init(site: .chatGPT, remote: "name", prompt: "再想一个。", reply: "星期六的灯塔。每周亮一次，让老朋友知道你在。"),
        .init(site: .claude, remote: "letter", prompt: "记得小时候，每个周六都有人来家里换书。帮我从这里开头。",
              reply: "那时候我总盼着周六。有人敲门，带来一本旧书，也带来一下午的热闹。"),
        .init(site: .deepSeek, remote: "table", prompt: "旧木桌要留吗？", reply: nil, state: "question"),
        .init(site: .deepSeek, remote: "table", prompt: "它靠窗，下午有阳光。", reply: nil, state: "question"),
        .init(site: .chatGPT, remote: "photo", prompt: "怎么整理一箱没有日期的旧照片？", reply: "把认识的人和地点写在信封上。时间不确定的，留着下次见面一起认。"),
        .init(site: .claude, remote: "art", prompt: "周六的小展览，展签怎么写？", reply: "写清物品从哪里来，再留一句只有主人知道的事。")
    ]

    static func make(empty: Bool = false, allowCapture: @escaping () -> Bool = { true }) throws -> Workbench {
        let space = SpaceKey(id: UUID(), generation: UUID())
        let profiles = Dictionary(uniqueKeysWithValues: Site.allCases.map { site in
            let key = ProfileKey(space: space, id: UUID(), site: site)
            return (site, AccountProfile(key: key, dataStoreID: UUID(), principal: .init(subject: UUID(), organization: nil)))
        })
        let turns = examples.enumerated().map { index, entry in
            LocalTurn(id: String(index), site: entry.site.rawValue, conversation: entry.remote, prompt: entry.prompt,
                      answer: entry.reply, state: entry.state, origin: .account(profiles[entry.site]!.key, .standard))
        }
        let rows = [1, 0, 3, 2, 6, 5, 4, 8, 7, 9, 11, 10, 12, 13].map { turns[$0] }
        let library = try AccountLibrary(profiles: Array(profiles.values), sample: empty ? [] : rows, allowCapture: allowCapture)
        try library.unlock(space, selecting: profiles.values.map(\.key))
        let names: [Site: String] = [.chatGPT: "示例 · 日常", .claude: "示例 · 写作", .deepSeek: "示例 · 私人"]
        let titles = ["postcard": "给书店画一张开业明信片", "opening": "周末开店的准备清单", "weekend": "周六开门的理由",
                      "name": "书店的名字", "letter": "给外婆的生日信", "table": "挑一张适合阅读的桌子",
                      "photo": "整理家庭相册", "art": "第一次做小型展览"]
        var headings: [ConversationKey: String] = [:]
        if !empty {
            for row in rows { headings[row.key] = titles[row.conversation] }
        }
        let model = Workbench(isolated: library, profileNames: names, exampleTitles: headings, samplePage: { site in
            guard let owner = profiles[site], let first = examples.first(where: { $0.site == site }),
                  let url = site.conversationURL(first.remote) else { throw AccountLibrary.Failure.invalidProfile }
            let html = try sampleHTML(site: site, remote: first.remote)
            let page = try AccountPage(isolated: library, profile: owner, url: url, evidence: owner.principal)
            page.view.loadHTMLString(html, baseURL: nil)
            return BrowserTab(sample: page, profileName: names[site]!)
        })
        if !empty {
            // Only this synthetic workspace starts with preselected, in-memory permissions.
            let a = model.recording[.chatGPT], c = model.recording[.claude]
            a.confirm(.full, editing: a.edit)
            c.confirm(.questions, editing: c.edit)
            let calendar: [String: Recap.Day] = [
                "postcard": .init(month: 12, day: 28), "opening": .init(month: 12, day: 22),
                "weekend": .init(month: 12, day: 15), "name": .init(month: 11, day: 9),
                "letter": .init(month: 10, day: 13), "table": .init(month: 9, day: 20),
                "photo": .init(month: 8, day: 4), "art": .init(month: 7, day: 8)
            ]
            var dates: [TurnReference: Recap.Day] = [:]
            for row in rows { dates[row.reference] = calendar[row.conversation] }
            model.recap.setExample(title: "海边的周末书店", dates: dates,
                                   note: "最后决定只在周六开门。那些每周来换书的人，才是我们想留下的。")
            for index in [7, 6, 2, 0] { model.toggleRecap(turns[index]) }
        }
        return model
    }

    private static func sampleHTML(site: Site, remote: String) throws -> String {
        guard let template = Bundle.main.url(forResource: "Bookshop", withExtension: "html") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let entries = examples.filter { $0.site == site && $0.remote == remote }
        let messages = entries.map { [$0.prompt, $0.reply ?? "先给门口留一条路，试过几个周末，再决定把书放在哪里。"] }
        let data = try JSONEncoder().encode(messages)
        let mark: String
        if site == .chatGPT, let file = Bundle.main.url(forResource: "chatgpt", withExtension: "svg") {
            mark = try String(contentsOf: file, encoding: .utf8)
        } else if let file = Bundle.main.url(forResource: site == .claude ? "claude" : "deepseek", withExtension: "png") {
            mark = "<img alt='' src='data:image/png;base64," + (try Data(contentsOf: file).base64EncodedString()) + "'>"
        } else { throw CocoaError(.fileNoSuchFile) }
        var html = try String(contentsOf: template, encoding: .utf8)
            .replacingOccurrences(of: "__MARK__", with: mark)
            .replacingOccurrences(of: "__SERVICE__", with: site.rawValue)
            .replacingOccurrences(of: "__ENTRIES__", with: data.base64EncodedString())
        if site == .chatGPT, let file = Bundle.main.url(forResource: "bookshop", withExtension: "png") {
            html = html.replacingOccurrences(of: "__POSTCARD__", with: try Data(contentsOf: file).base64EncodedString())
        }
        return html
    }
}
