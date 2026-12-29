import SwiftUI

struct RecordSettings: View {
    let model: Workbench
    @Environment(\.ink) private var ink
    @Environment(\.dismiss) private var dismiss
    @State private var editing: RecordingRule.Edit?
    @State private var review: RecordingCenter.ResumePlan?

    private var center: RecordingCenter { model.recording }

    var body: some View {
        if let editing {
            RuleEditor(rule: center[editing.site], edit: editing, close: { self.editing = nil })
        } else {
            VStack(spacing: 0) {
                HStack {
                    Text("本机记录").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    GlyphButton(symbol: "xmark", title: "关闭设置") { dismiss() }
                }.frame(height: 52).padding(.horizontal, 20)
                Divider()
                VStack(alignment: .leading, spacing: 12) {
                    VStack(spacing: 0) {
                        ForEach(center.all, id: \.site) { rule in
                            if rule.site != .chatGPT { Divider() }
                            Button { editing = rule.edit } label: {
                                HStack(spacing: 12) {
                                    ServiceMark(name: rule.site.rawValue, size: 21).accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(rule.site.rawValue).font(.system(size: 14, weight: .semibold))
                                        Text(rule.profileName).font(.system(size: 12)).foregroundStyle(ink.secondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 3) {
                                        Text(rule.choice.rawValue).foregroundStyle(rule.choice == .off ? ink.secondary : ink.accent)
                                        if rule.explanation != nil {
                                            Label(rule.label, systemImage: rule.symbol)
                                                .font(.system(size: 12)).foregroundStyle(rule.block == nil ? ink.secondary : ink.error)
                                        }
                                    }
                                    Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(ink.secondary)
                                }
                                .padding(.horizontal, 15).frame(minHeight: 62).contentShape(Rectangle())
                            }.buttonStyle(.plain).help("更改 " + rule.site.rawValue + " 的保存范围")
                        }
                    }
                    .background(ink.paper, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(ink.line))
                    Text(center.paused ? "全部记录已暂停。期间提交的问答不会补录。" :
                            model.mode == .preview ? "合成示例只保留在内存中，退出即清空。" : "仅本次运行有效。官网历史由各服务管理。")
                        .font(.system(size: 12)).foregroundStyle(ink.secondary).padding(.leading, 3)
                }.padding(22)
                Divider()
                HStack {
                    Button {
                        if center.paused { review = center.resumePlan }
                        else { center.pauseAll() }
                    } label: {
                        Label(center.paused ? "解除全局暂停…" : "暂停全部记录",
                              systemImage: center.paused ? "play.circle" : "pause.circle")
                            .frame(minHeight: 32).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(ink.accent)
                    Spacer()
                    Button("完成") { dismiss() }.buttonStyle(ActionStyle(primary: true)).keyboardShortcut(.defaultAction)
                }.padding(.horizontal, 22).frame(height: 60)
            }
            .frame(width: 476).foregroundStyle(ink.text).background(ink.chrome)
            .onExitCommand { dismiss() }
            .alert("解除全局暂停？", isPresented: Binding(get: { review != nil }, set: { if !$0 { review = nil } }),
                   presenting: review) { plan in
                Button("取消", role: .cancel) {}
                Button("解除暂停") { center.resume(plan) }
            } message: { plan in
                Text(reviewText(plan))
            }
        }
    }

    private func reviewText(_ plan: RecordingCenter.ResumePlan) -> String {
        let names = plan.entries.map { $0.site.rawValue + " · " + center[$0.site].profileName + " · " + $0.choice.rawValue }
        guard !names.isEmpty else { return "没有可恢复的站点。解除后所有站点仍不保存。" }
        return "仅恢复确认时仍获准的站点，只记录新提交。\n\n" + names.joined(separator: "\n") +
               "\n\n单独暂停、故障或身份待确认的站点不会恢复。"
    }
}

struct RuleEditor: View {
    let rule: RecordingRule
    let edit: RecordingRule.Edit
    let close: () -> Void
    @State private var selection: Retention
    @Environment(\.ink) private var ink

    init(rule: RecordingRule, edit: RecordingRule.Edit, close: @escaping () -> Void) {
        self.rule = rule
        self.edit = edit
        self.close = close
        _selection = State(initialValue: edit.choice)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                SiteLabel(name: rule.site.rawValue, size: 15)
                Text(rule.profileName).foregroundStyle(ink.secondary)
                Spacer()
                GlyphButton(symbol: "xmark", title: "关闭范围选择", action: close)
            }.frame(height: 50).padding(.horizontal, 20)
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                VStack(spacing: 0) {
                    ForEach([Retention.full, .questions, .curated, .off], id: \.self) { value in
                        if value != .full { Divider() }
                        option(value)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(ink.line))
                Text(footnote).font(.system(size: 12)).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(rule.edit != edit || rule.block != nil ? ink.error : ink.secondary)
            }.padding(.horizontal, 20).padding(.vertical, 16)
            Divider()
            HStack(spacing: 12) {
                if rule.choice != .off && rule.block == nil && !rule.globalPause {
                    Button(rule.paused ? "恢复本站记录" : "单独暂停本站") {
                        if rule.paused { rule.resume() } else { rule.pause() }
                        close()
                    }.buttonStyle(.plain).foregroundStyle(ink.accent).disabled(rule.edit != edit)
                }
                Spacer()
                Button("取消", action: close).buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
                Button(rule.block == .write && selection != .off ? "确认并重试" : "确认") {
                    if rule.confirm(selection, editing: edit) { close() }
                }.buttonStyle(ActionStyle(primary: true)).disabled(!canConfirm).keyboardShortcut(.defaultAction)
            }.padding(.horizontal, 20).frame(height: 58)
        }
        .frame(width: 476).foregroundStyle(ink.text).background(ink.chrome)
    }

    private var canConfirm: Bool {
        guard rule.edit == edit else { return false }
        if selection == .off { return true }
        return rule.canChoose && !rule.globalPause && (selection != edit.choice || rule.block != nil)
    }

    private var footnote: String {
        if rule.edit != edit { return "页面或授权已变化。请取消后重新选择。" }
        if let message = rule.explanation { return message }
        if rule.profile == nil {
            if rule.tab == nil { return "仅预选本次范围。打开官网确认测试会话后才能记录。" }
            return "仅限已获准的测试会话。记录未关联账号，只影响之后的提交。切换范围会释放未精选的回答。"
        }
        return "只影响之后的提交。已存记录不变，生成中只保留已写入部分，未精选的回答会释放。"
    }

    private func option(_ value: Retention) -> some View {
        let active = selection == value
        return Button { selection = value } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: active ? "circle.inset.filled" : "circle")
                    .foregroundStyle(active ? ink.accent : ink.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(value.rawValue).font(.system(size: 14, weight: .medium))
                    Text(value.description).font(.system(size: 12)).lineLimit(2)
                        .multilineTextAlignment(.leading).foregroundStyle(ink.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).frame(minHeight: 63)
            .background(active ? ink.selected : ink.paper)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
         .disabled(value != .off && (!rule.canChoose || rule.globalPause))
    }
}
