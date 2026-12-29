import SwiftUI
import WebKit

private struct Website: NSViewRepresentable {
    let view: WKWebView
    func makeNSView(context: Context) -> WKWebView { view }
    func updateNSView(_ host: WKWebView, context: Context) {}
}

struct WebsiteView: View {
    let model: Workbench
    @Bindable var tab: BrowserTab
    @Environment(\.ink) private var ink
    @State private var checking = false
    @State private var detail: String?
    @State private var requestedScope: Retention?
    @State private var selected: LocalTurn?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                Button { model.library() } label: { Label("本地记录", systemImage: "chevron.left") }
                    .buttonStyle(ActionStyle()).help("返回本地记录 ⌘0")
                ForEach(Site.allCases, id: \.self) { site in
                    Button { model.show(site) } label: { SiteLabel(name: site.rawValue) }
                        .buttonStyle(ActionStyle(selected: site == tab.site))
                        .accessibilityAddTraits(site == tab.site ? .isSelected : [])
                }
                Spacer(minLength: 2)
                Menu {
                    ForEach(Retention.allCases, id: \.self) { scope in
                        Button {
                            if scope != tab.scope { requestedScope = scope }
                        } label: {
                            if tab.scope == scope { Label(scope.rawValue, systemImage: "checkmark") }
                            else { Text(scope.rawValue) }
                        }
                    }
                } label: {
                    Label(tab.scope.rawValue, systemImage: tab.scope == .off ? "circle.slash" : "internaldrive")
                }
                .frame(width: 141).help("本站本次运行的保存范围")
                Button("核对本页") {
                    checking = true
                    Task {
                        let message = await tab.compare()
                        checking = false
                        if model.page == .browser(tab.site), model.browsers[tab.site] === tab { detail = message }
                    }
                }.buttonStyle(ActionStyle()).disabled(checking)
            }
            .padding(.horizontal, 16).frame(height: 53)
            HStack(spacing: 6) {
                GlyphButton(symbol: "chevron.backward", title: "返回上一页") { tab.view.goBack() }
                GlyphButton(symbol: "arrow.clockwise", title: "重新载入官网") { tab.view.reload() }
                Text(tab.host).lineLimit(1).truncationMode(.middle)
                Spacer()
                if let problem = tab.issue {
                    Text(problem).foregroundStyle(ink.error)
                    GlyphButton(symbol: "xmark", title: "收起提示") { tab.issue = nil }
                } else {
                    Text(tab.status).lineLimit(2)
                }
                if let value = tab.selection {
                    Button("精选这条回答") { selected = value }.buttonStyle(ActionStyle(selected: true))
                }
            }
            .font(.system(size: 12)).foregroundStyle(ink.secondary)
            .padding(.horizontal, 14).padding(.bottom, 5)
            Rectangle().fill(ink.line).frame(height: 1)
            Website(view: tab.view)
        }
        .onChange(of: tab.selection) { _, current in
            if selected != current { selected = nil }
        }
        .onDisappear { selected = nil; detail = nil; requestedScope = nil }
        .alert("核对本页", isPresented: Binding(get: { detail != nil }, set: { if !$0 { detail = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(detail ?? "") }
        .alert("更改 \(tab.site.rawValue) 保存范围？",
               isPresented: Binding(get: { requestedScope != nil }, set: { if !$0 { requestedScope = nil } }),
               presenting: requestedScope) { value in
            Button("取消", role: .cancel) {}
            Button(value.rawValue) { tab.issue = nil; tab.configure(value) }
        } message: { value in
            Text(value.description + "\n本次运行有效，更改不会补录或删除历史。正在保存的回答会停留在已写入的部分，未精选的临时回答会释放。")
        }
        .alert("保留这条回答？", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }),
               presenting: selected) { turn in
            Button("取消", role: .cancel) {}
            Button("保留到精选") { Task { await tab.keep(turn.id) } }
        } message: { turn in
            Text(verbatim: "将核对并保留完整回答。\n\n提问\n" + String(turn.prompt.prefix(100)) +
                 "\n\n回答预览\n" + String((turn.answer ?? "").prefix(200)))
        }
    }
}
