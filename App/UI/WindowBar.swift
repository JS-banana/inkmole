import SwiftUI

struct WindowBar: View {
    let model: Workbench
    let width: CGFloat
    let compactLookup: Bool
    let paired: Bool
    @Environment(\.ink) private var ink

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                if model.hasWebsites {
                    ServiceSwitcher(current: model.page == .web && !compactLookup ? model.currentSite : nil,
                                    second: paired ? model.pair?.other(than: model.currentSite) : nil,
                                    status: { model.recording[$0].label },
                                    choose: { model.switchWebsite($0, width: width) })
                } else {
                    BrandMark().frame(width: 28, height: 28)
                    Text(Brand.product).font(.system(size: 15, weight: .semibold)).padding(.leading, 6)
                }
                Spacer(minLength: 0)
                actions
            }
            .padding(.leading, 96).padding(.trailing, 15)
            Group {
                switch model.page {
                case .start:
                    Text(Brand.displayName).foregroundStyle(ink.secondary)
                case .web:
                    if compactLookup { Text("搜本机").fontWeight(.medium) }
                    else if !paired, let tab = model.currentTab { SourceButton(model: model, tab: tab).id(tab.site) }
                case .history, .recap:
                    if model.recap.available {
                        Picker("本机资料", selection: Binding(get: { model.page == .recap }, set: { recap in
                            if recap { model.showRecap() } else { model.library() }
                        })) {
                            Text("记录").tag(false)
                            Text("回顾").tag(true)
                        }.pickerStyle(.segmented).labelsHidden().frame(width: 125)
                    } else { Text("本机记录").fontWeight(.medium) }
                case .compare: Text("本机对比").fontWeight(.medium)
                case .rehearsal: Text("同题演练 · 不联网").fontWeight(.medium)
                }
            }.padding(.horizontal, 228)
        }
        .frame(height: 48).background(ink.chrome)
        .overlay(alignment: .bottom) { Rectangle().fill(ink.line).frame(height: 1) }
    }

    private var splitTitle: String {
        if model.pair != nil { return paired ? "结束并排" : "已暂时收起另一列，点按结束并排" }
        if model.lookingUp { return "请先收起查找再并排" }
        return width < WebsitePair.minimumWidth ? "加宽窗口后可并排网页" : "并排网页"
    }

    private var actions: some View {
        HStack(spacing: 4) {
            if compactLookup || (model.page != .web && model.page != .start && model.hasWebsites) {
                Button { model.backToChat() } label: {
                    Label("返回 " + (model.currentSite?.rawValue ?? "聊天"), systemImage: "chevron.left")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(ink.accent)
                        .padding(.horizontal, 6).frame(minHeight: 30).contentShape(Rectangle())
                }.buttonStyle(.plain)
            } else {
                if model.page == .web && model.hasWebsites {
                    GlyphButton(symbol: "rectangle.split.2x1", title: splitTitle, active: model.pair != nil) {
                        model.togglePair(width: width)
                    }
                    .disabled(!model.canTogglePair(width: width))
                }
                GlyphButton(symbol: "magnifyingglass", title: "搜本机 ⇧⌘K", active: model.lookingUp) {
                    if model.lookingUp { model.escapeLookup(composing: false) } else { model.search() }
                }
                GlyphButton(symbol: "book", title: "本机记录 ⌘0", active: model.page == .history) { model.library() }
            }
            if model.hasWebsites {
                Rectangle().fill(ink.line).frame(width: 1, height: 20).padding(.horizontal, 5)
                GlyphButton(symbol: model.recording.paused ? "pause.circle.fill" : "slider.horizontal.3", title: model.recording.paused ? "全部记录已暂停 · 设置 ⌘," : "本机记录设置 ⌘,") { model.showingSettings = true }
            }
        }
    }
}

struct StartView: View {
    let model: Workbench
    @Environment(\.ink) private var ink

    var body: some View {
        VStack(spacing: 16) {
            BrandMark().frame(width: 76, height: 76)
            Text("今天，想和谁聊？").font(.system(size: 23, weight: .semibold))
            Text(model.mode == .preview ? "示例网页仅供试写，关闭窗口后还原。" : "选择后才会打开官网。本次启动默认不保存。")
                .foregroundStyle(ink.secondary).font(.system(size: 14))
            HStack(spacing: 12) {
                ForEach(Site.allCases, id: \.self) { site in
                    Button { model.visit(site) } label: {
                        SiteLabel(name: site.rawValue, size: 15).frame(minWidth: 96, minHeight: 42)
                    }.buttonStyle(ActionStyle()).help(site.url.host ?? site.rawValue)
                }
            }.padding(.vertical, 6)
            if model.unreadable || model.missingLibrary {
                Label(model.unreadable ? "无法读取资料库，已暂停保存。请检查原位置与权限。" : "未找到资料库。可以先浏览，也可以打开本机记录检查原位置。",
                      systemImage: "externaldrive.badge.exclamationmark").foregroundStyle(ink.error)
            }
            Button { model.library() } label: { Label("打开本机记录", systemImage: "book").frame(minHeight: 30) }
                .buttonStyle(.plain).foregroundStyle(ink.accent)
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ink.paper)
    }
}
