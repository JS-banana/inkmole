import SwiftUI

/// Hand-written examples only. The preview build never opens a live store or website.
enum PreviewGallery {
    static let turns: [LocalTurn] = {
        func item(_ id: String, _ site: Site, _ conversation: String, _ q: String, _ a: String?,
                  _ state: String = "complete") -> LocalTurn {
            LocalTurn(id: id, site: site.rawValue, conversation: conversation, prompt: q, answer: a, state: state)
        }
        return [
            item("01", .claude, "a", "把路线写在一张明信片的背面，留一句话给第一次来的人。", "沿着风走。看见河面上的第一道金光，就知道快到桥边了。"),
            item("02", .chatGPT, "b", "为旧书市集设计一枚藏书票", "把一页微微掀起的书角画成树荫，树下留出写名字的空白。", "kept"),
            item("03", .deepSeek, "c", "怎么让咖啡的果香更明显？", nil, "question"),
            item("04", .claude, "d", "把展览导语改得更像一封信", "亲爱的来访者，\n\n我们把过去一年的光线收进了这间小屋。推开第一道门时，请先停一停。", "partial"),
            item("05", .chatGPT, "e", Rehearsal.example, "潮汐书屋\n\n潮水有自己的时间表，这家小店也是。每逢周末，书和人一起回到海边。"),
            item("06", .deepSeek, "e", Rehearsal.example, "浪间一页\n\n海浪翻过沙滩，就像手指翻过纸页。名字很短，印在书签或门楣上都合适。"),
            item("07", .claude, "e", Rehearsal.example, "星期六的灯塔\n\n把一周里最松弛的那一天写进店名。远处的灯指引船靠岸，近处的灯留给晚归的读者。", "kept"),
            item("08", .claude, "a", "如果下午下雨，哪里适合停一会儿？", "把书店留在下午。靠窗的旧木桌朝西，窗外就是梧桐。雨下得大时，可以先去隔壁的面馆吃一碗热汤面。\n\n雨停了再过桥，看看石阶上倒映的天空。"),
            item("09", .chatGPT, "f", "Swift 里如何保留原文中的空行？", "let rows = text.split(separator: \"\\n\", omittingEmptySubsequences: false)"),
            item("10", .deepSeek, "g", "我在做一个关于河流与城市的摄影项目，怎么安排六个月的拍摄计划，让同一个街区的变化有迹可循？",
                 String(repeating: "沿着河岸记录同一段街景，每次保持相同的机位。比较早晨的光线、路人的走向与店铺门前的物件。\n\n", count: 14)),
            item("11", .claude, "a", "留一个下午，沿着运河慢慢走", """
                 从拱桥北边的旧码头出发，顺着石板路往南走。不必急着过桥，河对岸的老房子更适合隔着水看。

                 第一站  ·  桥下的旧书店
                 门口放着两把竹椅。挑一本薄书，坐到靠窗的位置，等午后的阳光从屋檐挪到书背上。

                 第二站  ·  临水的茶馆
                 沿河再走一刻钟，在渡口前转进小巷。要一壶桂花乌龙，看最后一班水上巴士拐过河湾。
                 """, "kept")
        ]
    }()

    static func render(into directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        func frame<V: View>(_ view: V, _ name: String, width: CGFloat = 1180, height: CGFloat = 760,
                            dark: Bool = false) throws {
            let body = view.frame(width: width, height: height)
                .environment(\.colorScheme, dark ? .dark : .light).environment(\.locale, Locale(identifier: "zh_CN"))
            let host = NSHostingView(rootView: body)
            host.frame = NSRect(x: 0, y: 0, width: width, height: height)
            host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            host.layoutSubtreeIfNeeded()
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(height),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { throw Failure.render }
            rep.size = host.frame.size
            host.cacheDisplay(in: host.bounds, to: rep)
            guard let data = rep.representation(using: .png, properties: [:]) else { throw Failure.render }
            try data.write(to: directory.appending(path: name + ".png"), options: .atomic)
            print("Rendered", name)
        }

        let settings = try Bookshop.make()
        let policy = Palette(dark: false, strong: false)
        try frame(RecordSettings(model: settings).environment(\.ink, policy), "settings", width: 476, height: 375)
        let rule = settings.recording[.claude]
        try frame(RuleEditor(rule: rule, edit: rule.edit, close: {}).environment(\.ink, policy),
                  "scope", width: 476, height: 444)
        rule.pause()
        settings.recording.pauseAll()
        let night = Palette(dark: true, strong: true)
        try frame(RecordSettings(model: settings).environment(\.ink, night), "paused", width: 476, height: 375, dark: true)
        try frame(NoteEditor(model: settings, edit: settings.recap.edit).environment(\.ink, policy),
                  "note", width: 492, height: 330)
        settings.close()
        let management = try Bookshop.make()
        defer { management.close() }
        let thread = management.history.rows[0].key
        management.beginExport(thread)
        guard let request = management.exportRequest else { throw Failure.render }
        try frame(ExportSheet(model: management, request: request).environment(\.ink, policy)
                      .frame(width: 548, height: 472).background(policy.chrome),
                  "export", width: 548, height: 472)
        let json = ExportChoice(target: .visible, role: .answers, format: .jsonl)
        try frame(ExportSheet(model: management, request: request, initial: json).environment(\.ink, night)
                      .frame(width: 548, height: 472).background(night.chrome),
                  "export-answers", width: 548, height: 472, dark: true)
        management.exportRequest = nil
        let target = management.history.rows.first { $0.conversation == "weekend" }!
        for item in [RemovalTarget.answer(target.reference), .conversation(thread)] {
            management.askRemoval(item)
            guard let ticket = management.requestRemoval else { throw Failure.render }
            management.confirmRemoval(ticket)
        }
        try frame(TrashSheet(model: management).environment(\.ink, policy)
                      .frame(width: 504, height: 396).background(policy.chrome),
                  "trash", width: 504, height: 396)

        let demo = try AccountDemo()
        try frame(AccountPreview(demo: demo), "personal", width: 1000, height: 620)
        demo.select(second: true)
        try frame(AccountPreview(demo: demo), "travel", width: 800, height: 550)
        demo.open(work: true)
        try frame(AccountPreview(demo: demo), "work", width: 800, height: 550, dark: true)
        demo.lock()
        try frame(AccountPreview(demo: demo), "locked", width: 800, height: 550)
        demo.model.close()

        let model = Workbench(mode: .preview, sample: turns)
        let home = WorkbenchView(model: model)
        try frame(home, "reader")
        try frame(home, "reader-dark", dark: true)
        try frame(home, "reader-small", width: 800, height: 550)
        try frame(WorkbenchView(model: model, forceContrast: true), "contrast", width: 890, height: 610)
        try frame(WorkbenchView(model: model, forceContrast: true), "contrast-dark", width: 800, height: 550, dark: true)
        try frame(ServiceSamples(), "service-marks", width: 500, height: 264)
        try frame(IconSizes(), "icons", width: 470, height: 200)
        try frame(OutlineProposal(rows: turns), "outline")
        model.query = "雨"
        try frame(home, "search")
        model.query = "书店"
        try frame(home, "search-many", width: 800, height: 550)
        model.stepMatch(1)
        try frame(home, "next-match", width: 800, height: 550, dark: true)
        model.sidebarHidden = true
        try frame(home, "focused", width: 800, height: 550)
        model.sidebarHidden = false
        model.query = "not-a-match"
        try frame(home, "no-results")
        model.clearFilters()
        model.savedOnly = true
        try frame(home, "kept", width: 1000, height: 640, dark: true)
        model.savedOnly = false
        model.select(turns[3].reference)
        try frame(home, "partial")
        model.select(turns[9].reference)
        try frame(home, "overflow", width: 800, height: 550)
        for row in turns[4...6] { model.toggleComparison(row) }
        model.page = .compare
        try frame(home, "comparison")
        try frame(home, "comparison-dark", dark: true)
        try frame(home, "comparison-small", width: 800, height: 550)
        try frame(home, "comparison-limit", width: 984, height: 550)
        try frame(WorkbenchView(model: model, forceContrast: true), "comparison-contrast", width: 800, height: 550, dark: true)
        let stress = [String(repeating: "同一个问题在两份回答里有什么不同？", count: 6),
                      String(repeating: "请保留完整输入，不要归一化。", count: 8)]
        let longRows = Site.allCases.enumerated().map { i, site in
            LocalTurn(id: String(i), site: site.rawValue, conversation: "long", prompt: stress[i % 2],
                      answer: i == 1 ? String(repeating: "let_long_variable", count: 180) :
                        String(repeating: "请保留这段长文中的空行与缩进。\n\n    第二段包括代码和中文。", count: 90),
                      state: i == 2 ? "partial" : "complete")
        }
        let long = Workbench(mode: .preview, sample: longRows)
        longRows.forEach { long.toggleComparison($0) }
        long.page = .compare
        try frame(WorkbenchView(model: long), "comparison-long", width: 800, height: 550)
        long.close()
        for row in turns[4...6] { model.toggleComparison(row) }
        for row in turns.filter({ $0.conversation == "a" }).reversed() { model.toggleComparison(row) }
        try frame(home, "repeated-site", width: 800, height: 550)
        model.page = .rehearsal
        try frame(home, "draft", width: 930, height: 650)
        model.trial.prepare()
        try frame(home, "preview", width: 820, height: 570, dark: true)
        model.trial.showExampleFailure()
        try frame(home, "failure")
        try frame(home, "failure-dark", dark: true)
        try frame(home, "failure-small", width: 800, height: 550)
        model.trial.follow(.claude)
        model.trial.current.draft = "改成四个字试试。"
        try frame(home, "branch", width: 900, height: 620)
        model.trial.current.prepare()
        try frame(home, "branch-confirm", width: 800, height: 550)
        model.trial.backToGroup()
        model.trial.showExampleFailure(unknown: true)
        try frame(home, "unconfirmed", width: 1050, height: 610)
        let empty = Workbench(mode: .preview)
        try frame(WorkbenchView(model: empty), "empty", width: 840, height: 600)
        let ink = Palette(dark: false, strong: false)
        try frame(MissingLibrary(canCreate: true, retry: {}, browse: { _ in }, create: {})
            .background(ink.paper).foregroundStyle(ink.text).environment(\.ink, ink),
            "missing-library", width: 550, height: 480)
        empty.unreadable = true
        try frame(WorkbenchView(model: empty), "unavailable", width: 840, height: 600)
    }
    private enum Failure: Error { case render }
}

/// Alternative B explores recall across submissions before committing to a thread.
private struct OutlineProposal: View {
    let rows: [LocalTurn]
    private let palette = Palette(dark: false, strong: false)
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                BrandMark().frame(width: 32, height: 32)
                Text(Brand.product).font(.system(size: 18, weight: .semibold, design: .rounded))
                Spacer()
                Label("搜索提问与回答", systemImage: "magnifyingglass").foregroundStyle(palette.secondary)
                Spacer()
                Label("精选", systemImage: "bookmark")
                Label("对比台", systemImage: "rectangle.split.2x1")
            }.padding(.horizontal, 32).frame(height: 64).background(palette.sidebar)
            VStack(alignment: .leading, spacing: 2) {
                Text("最近提问").font(.system(size: 26, weight: .semibold)).padding(.bottom, 14)
                ForEach(Array(rows.prefix(7))) { row in
                    Divider()
                    HStack(spacing: 20) {
                        SiteLabel(name: row.site).frame(width: 110, alignment: .leading)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(row.title).font(.system(size: 16, weight: .medium)).lineLimit(1)
                            Text(row.answer ?? "没有保存回答").font(.system(size: 13)).lineLimit(1).foregroundStyle(palette.secondary)
                        }
                        Spacer()
                        if row.state == "kept" { Image(systemName: "bookmark.fill").foregroundStyle(palette.accent) }
                        Image(systemName: "chevron.right").foregroundStyle(palette.secondary)
                    }.frame(height: 73)
                }
            }.frame(maxWidth: 910).padding(.top, 38)
            Spacer()
        }.foregroundStyle(palette.text).background(palette.paper)
    }
}

/// Render the bundled ICNS, including the sidebar size, without substituting an exploration asset.
private struct IconSizes: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach([false, true], id: \.self) { dark in
                let ink = Palette(dark: dark, strong: false)
                HStack(spacing: 18) {
                    BrandMark().frame(width: 32, height: 32)
                    Text(Brand.product).font(.system(size: 19, weight: .semibold, design: .rounded))
                    Spacer()
                    ForEach([64, 32, 16], id: \.self) { size in
                        BrandMark().frame(width: CGFloat(size), height: CGFloat(size)).frame(width: 68)
                    }
                }
                .foregroundStyle(ink.text).padding(.horizontal, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(ink.sidebar)
            }
        }
    }
}

private struct ServiceSamples: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<4) { i in
                let ink = Palette(dark: !i.isMultiple(of: 2), strong: i > 1)
                HStack(spacing: 22) {
                    ServiceSwitcher(current: .chatGPT, second: i < 2 ? nil : .claude, status: { _ in "不保存" }) { _ in }
                    ForEach(Site.allCases, id: \.self) { site in SiteLabel(name: site.rawValue) }
                }
                .foregroundStyle(ink.text).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ink.chrome).environment(\.ink, ink)
            }
        }
    }
}
