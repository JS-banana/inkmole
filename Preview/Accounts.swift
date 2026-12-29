import SwiftUI

/// These controls are compiled into the preview bundle only. No live identity is implied.
@MainActor @Observable
final class AccountDemo {
    private let personal: [AccountProfile]
    private let work: [AccountProfile]
    private let library: AccountLibrary
    let model: Workbench
    private(set) var working = false
    private(set) var second = false
    private(set) var locked = false

    // Use writable key paths for both pickers. A delayed picker update must
    // never perform the explicit reopen action on a locked workspace.
    var workSelection: Bool {
        get { working }
        set {
            guard !locked, newValue != working else { return }
            open(work: newValue)
        }
    }

    var travelSelection: Bool {
        get { second }
        set {
            guard newValue != second else { return }
            select(second: newValue)
        }
    }

    init() throws {
        let sharedID = UUID()
        func profiles(second: Bool) -> [AccountProfile] {
            let space = SpaceKey(id: UUID(), generation: UUID())
            func profile(_ site: Site, _ id: UUID) -> AccountProfile {
                AccountProfile(key: ProfileKey(space: space, id: id, site: site), dataStoreID: UUID(),
                               principal: AccountPrincipal(subject: UUID(), organization: nil))
            }
            let defaults = [profile(.chatGPT, sharedID), profile(.claude, UUID())]
            return second ? defaults + [profile(.chatGPT, UUID())] : defaults
        }
        personal = profiles(second: true)
        work = profiles(second: false)
        let prompt = "周五下午，怎么安排两个小时？"
        func row(_ profile: AccountProfile, _ id: String, _ answer: String, kept: Bool = false) -> LocalTurn {
            LocalTurn(id: id, site: profile.key.site.rawValue, conversation: "shared",
                      prompt: id == "1" ? prompt : "如果下雨呢？", answer: answer, state: kept ? "kept" : "complete",
                      origin: .account(profile.key, .standard))
        }
        let sample = [
            row(personal[0], "2", "去街角的旧书店。窗边有一张长木桌，正好可以摊开一本画册。"),
            row(personal[0], "1", "从家走去河边，沿着步道去看那座石桥。回程在街角买一束花。", kept: true),
            row(personal[2], "2", "到码头旁的海事博物馆看看老航线图，等雨停再去看海。", kept: true),
            row(personal[2], "1", "从码头坐渡轮到对岸。留一小时沿着海边散步，日落前乘船回来。"),
            row(personal[1], "1", "挑一本还没读完的书。前九十分钟用来阅读，最后半小时写几行笔记。"),
            row(work[0], "2", "把现场走查改成线上评审，准备好原型和测试记录。"),
            row(work[0], "1", "先过一遍周报，再和设计组确认下周需要验证的三个问题。", kept: true),
            row(work[1], "1", "留一小时复盘本周访谈，把剩下的时间用来排下周的项目计划。")
        ]
        library = try AccountLibrary(profiles: personal + work, sample: sample)
        try library.unlock(personal[0].key.space, selecting: [personal[0].key, personal[1].key])
        model = Workbench(isolated: library)
    }

    func open(work useWork: Bool) {
        let owners = useWork ? work : personal
        do {
            try library.unlock(owners[0].key.space, selecting: [owners[0].key, owners[1].key])
            working = useWork
            second = false
            locked = false
        } catch { model.problem = "未能打开示例空间。" }
    }

    func select(second value: Bool) {
        guard !working, !locked else { return }
        do {
            try library.select(personal[value ? 2 : 0].key)
            second = value
        } catch { model.problem = "未能切换示例档案。" }
    }

    func lock() {
        library.lock()
        locked = true
    }
}

struct AccountPreview: View {
    @Bindable var demo: AccountDemo
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var ink: Palette { Palette(dark: scheme == .dark, strong: contrast == .increased) }

    var body: some View {
        content
            .foregroundStyle(ink.text)
            .background(ink.sidebar)
            .buttonStyle(ActionStyle())
            .tint(ink.accent)
            .environment(\.ink, ink)
    }

    @ViewBuilder private var content: some View {
        if demo.locked {
            VStack(spacing: 16) {
                Image(systemName: "lock").font(.system(size: 30))
                Text(demo.working ? "工作示例已锁定" : "个人示例已锁定").font(.title2)
                Text("示例内容已隐藏，搜索与未确认的操作已清空。重新打开无需密码。")
                    .foregroundStyle(ink.secondary)
                HStack {
                    Button(demo.working ? "继续工作示例" : "继续个人示例") { demo.open(work: demo.working) }
                        .buttonStyle(ActionStyle(primary: true))
                    Button(demo.working ? "打开个人示例" : "打开工作示例") { demo.open(work: !demo.working) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Picker("资料空间", selection: $demo.workSelection) {
                        Text("个人").tag(false)
                        Text("工作").tag(true)
                    }.pickerStyle(.segmented).fixedSize()
                    if demo.working {
                        HStack(spacing: 5) { SiteLabel(name: "ChatGPT"); Text("· 设计组") }
                    } else {
                        Picker(selection: $demo.travelSelection) {
                            Text("日常").tag(false)
                            Text("旅行").tag(true)
                        } label: { SiteLabel(name: "ChatGPT") }.pickerStyle(.segmented).fixedSize()
                    }
                    HStack(spacing: 5) {
                        SiteLabel(name: "Claude")
                        Text(demo.working ? "· 项目组" : "· 阅读")
                    }.foregroundStyle(ink.secondary)
                    Spacer(minLength: 0)
                    Button { demo.lock() } label: { Label("锁定示例", systemImage: "lock") }
                }
                .font(.system(size: 13)).padding(.leading, 96).padding(.trailing, 14).frame(height: 48)
                Divider()
                WorkbenchView(model: demo.model)
            }
        }
    }
}
