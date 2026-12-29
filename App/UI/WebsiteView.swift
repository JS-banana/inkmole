import SwiftUI
import WebKit

/// Keep each WKWebView attached exactly once for its entire session. Visibility
/// and geometry can change without removing the first responder's document.
struct WebsiteView: NSViewRepresentable {
    let tabs: [Site: BrowserTab]
    let visible: [Site]
    let restoring: Bool

    func makeNSView(context: Context) -> WebContainer { WebContainer() }

    func updateNSView(_ host: WebContainer, context: Context) {
        host.display(tabs, visible: visible, restoring: restoring)
    }

    final class WebContainer: NSView {
        private var views: [Site: WKWebView] = [:]
        private var visible: [Site] = []

        func display(_ tabs: [Site: BrowserTab], visible: [Site], restoring: Bool) {
            for (site, view) in views where tabs[site]?.view !== view {
                view.removeFromSuperview()
                views[site] = nil
            }
            for (site, tab) in tabs where views[site] == nil {
                views[site] = tab.view
                addSubview(tab.view)
            }
            let previous = self.visible
            if let focused = window?.firstResponder as? NSView {
                for site in previous where !visible.contains(site) {
                    if let view = views[site], focused === view || focused.isDescendant(of: view) {
                        tabs[site]?.lastResponder = focused
                    }
                }
            }
            self.visible = visible
            for (site, view) in views {
                let hidden = !visible.contains(site)
                if view.isHidden != hidden { view.isHidden = hidden }
            }
            needsLayout = true
            if restoring, visible.count == 1, let site = visible.first, !previous.contains(site),
               let view = views[site], let tab = tabs[site], let responder = tab.lastResponder {
                // Never read editor text or synthesize a click. Reuse only the old
                // first responder while this exact document is still on screen.
                Task { @MainActor [weak self, weak view, weak responder, weak tab] in
                    guard let self, let view, let responder, let window = view.window, tab?.lastResponder === responder,
                          window.isKeyWindow, window.attachedSheet == nil, self.visible == [site],
                          responder.window === window, !view.isHidden,
                          window.firstResponder === window || window.firstResponder == nil else { return }
                    window.makeFirstResponder(responder)
                }
            }
        }

        override func layout() {
            super.layout()
            let columnWidth = floor((bounds.width - 1) / 2)
            for (index, site) in visible.enumerated() {
                guard let view = views[site] else { continue }
                let frame: NSRect
                if visible.count == 2 && bounds.width > 1 {
                    let x: CGFloat = index == 0 ? 0 : columnWidth + 1
                    frame = NSRect(x: x, y: 0, width: index == 0 ? columnWidth : bounds.width - x, height: bounds.height)
                } else { frame = bounds }
                if view.frame != frame { view.frame = frame }
            }
        }
    }
}

struct SourceButton: View {
    let model: Workbench
    let tab: BrowserTab
    @Environment(\.ink) private var ink
    @State private var presented = false
    @State private var hovered = false

    var body: some View {
        let rule = model.recording[tab.site]
        let issue = tab.issue != nil || rule.block != nil || !tab.isAvailable || tab.needsAttention
        let label = tab.issue != nil || tab.needsAttention ? "请检查" : tab.selection != nil ? "可精选" : rule.label
        let icon = issue ? "exclamationmark.triangle" : tab.selection != nil ? "bookmark" : tab.generating ? "hourglass" : rule.symbol
        Button {
            model.interact(with: tab)
            presented.toggle()
        } label: {
            HStack(spacing: 10) {
                Text(verbatim: tab.host).font(.system(size: 13, weight: .semibold)).truncationMode(.middle)
                Text(tab.profileName).font(.system(size: 12)).foregroundStyle(ink.secondary)
                Rectangle().fill(ink.line).frame(width: 1, height: 15)
                Label(label, systemImage: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(issue ? ink.error : tab.scope == .off ? ink.secondary : ink.accent)
                    .fixedSize()
            }
            .lineLimit(1).padding(.horizontal, 11).frame(height: 32)
            .background(hovered || presented ? ink.hover : .clear, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(tab.site.rawValue + " · 本机记录与网页操作")
        .popover(isPresented: $presented, arrowEdge: .bottom) {
            PagePanel(model: model, tab: tab)
                .environment(\.ink, ink).foregroundStyle(ink.text).tint(ink.accent)
        }
    }
}

struct PagePanel: View {
    let model: Workbench
    let tab: BrowserTab
    @Environment(\.ink) private var ink
    @Environment(\.dismiss) private var dismiss
    @State private var checkID: UUID?
    @State private var detail: String?
    @State private var selectedID: String?

    private var rule: RecordingRule { model.recording[tab.site] }

    var body: some View {
        let candidate = tab.selection.flatMap { $0.id == selectedID ? $0 : nil }
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 11) {
                ServiceMark(name: tab.site.rawValue, size: 20).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tab.site.rawValue).font(.system(size: 14, weight: .semibold))
                    Text(tab.profileName).font(.system(size: 12)).foregroundStyle(ink.secondary)
                }
                Spacer()
                GlyphButton(symbol: "xmark", title: "收起网页操作") { dismiss() }
            }
            if !tab.isSample {
                Text(verbatim: tab.host).textSelection(.enabled).font(.callout)
            }
            status
            if let value = tab.selection {
                Button("精选这条回答") { selectedID = value.id }.buttonStyle(ActionStyle(selected: true))
            }
            Divider()
            Button {
                let edit = rule.edit
                dismiss()
                model.editRule = edit
            } label: {
                HStack {
                    Label("本机记录", systemImage: rule.choice.symbol)
                    Spacer()
                    Text(rule.choice.rawValue).foregroundStyle(ink.accent)
                    Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(ink.secondary)
                }.frame(minHeight: 28).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if rule.block == .trash {
                Button("查看本机废纸篓") { dismiss(); model.showingTrash = true }
                    .buttonStyle(.plain).foregroundStyle(ink.accent)
            }
            if rule.choice != .off && rule.block == nil && !rule.globalPause {
                Button {
                    if rule.paused { rule.resume() } else { rule.pause() }
                } label: {
                    Label(rule.paused ? "恢复本机记录" : "暂停本机记录", systemImage: rule.paused ? "play.circle" : "pause.circle")
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Divider()
            HStack {
                if !tab.isSample {
                    GlyphButton(symbol: "chevron.backward", title: "返回上一页") { tab.view.goBack() }
                        .disabled(!tab.view.canGoBack)
                    GlyphButton(symbol: "arrow.clockwise", title: "重新载入官网") { tab.view.reload() }
                    Spacer()
                }
                Button {
                    detail = nil
                    checkID = UUID()
                } label: {
                    Label(checkID == nil ? "核对本页" : "正在核对…", systemImage: "checkmark.rectangle")
                        .frame(minHeight: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(ink.accent)
                .disabled(checkID != nil || !tab.isAvailable || rule.block == .trash || !model.recording.available)
            }
            if let detail { Text(verbatim: detail).font(.callout).lineSpacing(4) }
        }
        .font(.system(size: 13))
        .fixedSize(horizontal: false, vertical: true)
        .padding(18).frame(width: 298)
        .task(id: checkID) {
            guard let id = checkID else { return }
            let message = await tab.compare()
            guard !Task.isCancelled, checkID == id else { return }
            checkID = nil
            if model.page == .web, model.browsers[tab.site] === tab, !tab.view.isHidden {
                detail = message ?? "页面或授权已变化，请重新核对。"
            }
        }
        .onChange(of: rule.edit) { _, _ in detail = nil; checkID = nil; selectedID = nil }
        .onDisappear { checkID = nil; detail = nil; selectedID = nil }
        .alert("保留这条回答？", isPresented: Binding(get: { candidate != nil }, set: { if !$0 { selectedID = nil } }),
               presenting: candidate) { turn in
            Button("取消", role: .cancel) {}
            Button("保留到精选") { Task { await tab.keep(turn.id) } }
        } message: { turn in
            Text(verbatim: "将核对并保留完整回答。\n\n提问\n" + String(turn.prompt.prefix(100)) +
                 "\n\n回答预览\n" + String((turn.answer ?? "").prefix(200)))
        }
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let warning = tab.issue ?? rule.explanation {
                Label(warning, systemImage: rule.symbol).foregroundStyle(rule.block != nil || tab.issue != nil ? ink.error : ink.secondary)
            }
            if let receipt = tab.result, rule.block == nil && tab.issue == nil {
                Text(receipt.rawValue)
            } else if rule.explanation == nil && tab.issue == nil {
                Text(tab.status)
            }
            if tab.generating { Label("网页正在生成", systemImage: "hourglass") }
            if tab.result != nil && tab.needsAttention { Text(tab.status).foregroundStyle(ink.error) }
        }
        .font(.system(size: 12)).foregroundStyle(ink.secondary).lineSpacing(3)
    }
}

extension Retention {
    var shortName: String {
        switch self {
        case .off: "不保存"
        case .questions: "仅提问"
        case .curated: "选留"
        case .full: "问答"
        }
    }
    var symbol: String {
        switch self {
        case .off: "circle.slash"
        case .questions: "text.bubble"
        case .curated: "bookmark"
        case .full: "internaldrive"
        }
    }
}

struct PairSources: View {
    let model: Workbench
    let sites: [Site]
    @Environment(\.ink) private var ink

    var body: some View {
        HStack(spacing: 0) {
            ForEach(sites, id: \.self) { site in
                if site != sites.first { Rectangle().fill(ink.line).frame(width: 1) }
                if let tab = model.browsers[site] {
                    SourceButton(model: model, tab: tab)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay(alignment: .bottom) {
                            if site == model.currentSite { Capsule().fill(ink.marker).frame(width: 26, height: 2) }
                        }
                }
            }
        }
        .frame(height: 38).background(ink.chrome)
        .overlay(alignment: .bottom) { Rectangle().fill(ink.line).frame(height: 1) }
    }
}

struct PairChooser: View {
    let model: Workbench
    @Environment(\.ink) private var ink
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("选择并排的网页").font(.system(size: 16, weight: .semibold))
            Text("左侧保留 " + (model.currentSite?.rawValue ?? "当前页") + "。两边各自输入，互不共享内容。")
                .foregroundStyle(ink.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                ForEach(Site.allCases.filter { $0 != model.currentSite }, id: \.self) { site in
                    Button { model.beginPair(with: site) } label: {
                        HStack(spacing: 12) {
                            SiteLabel(name: site.rawValue, size: 15)
                            Spacer()
                            let rule = model.recording[site]
                            Text(rule.profileName).foregroundStyle(ink.secondary)
                            Label(rule.label, systemImage: rule.symbol)
                                .foregroundStyle(rule.block != nil ? ink.error : ink.accent)
                            Image(systemName: "chevron.right").font(.caption)
                        }.frame(minHeight: 48).padding(.horizontal, 15).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(ink.paper, in: RoundedRectangle(cornerRadius: 12))
            .overlay { Rectangle().fill(ink.line).frame(height: 1) }
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(ink.line))
            HStack {
                Spacer()
                Button("取消") { dismiss() }.buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
            }
        }
        .padding(22).frame(width: 450).foregroundStyle(ink.text).background(ink.chrome)
    }
}
