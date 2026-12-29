import SwiftUI

struct ExportSheet: View {
    let model: Workbench
    let request: ExportRequest
    @Environment(\.ink) private var ink
    @Environment(\.dismiss) private var dismiss
    @State private var choice: ExportChoice
    @State private var result: String?
    @State private var failed = false

    init(model: Workbench, request: ExportRequest, initial: ExportChoice? = nil) {
        self.model = model
        self.request = request
        _choice = State(initialValue: initial ?? ExportChoice(target: request.initial))
    }

    var body: some View {
        let document = try? model.exportPreview(choice, for: request)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("导出本机文字").font(.system(size: 16, weight: .semibold))
                Spacer()
                Text("合成演练").font(.callout).foregroundStyle(ink.secondary)
            }
            controls
            Divider()
            HStack {
                Text("文件全文").fontWeight(.medium)
                Spacer()
                if let document {
                    Text("\(document.fileName) · \(document.count) 条消息 · \(document.text.utf8.count) 字节")
                        .foregroundStyle(ink.secondary).monospacedDigit()
                }
            }.font(.system(size: 12))
            ScrollView {
                if let document {
                    Text(verbatim: document.text).font(.system(size: 12, design: .monospaced))
                        .lineSpacing(4).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                } else {
                    Text("所选范围没有可导出的文字。").foregroundStyle(ink.secondary).padding(24)
                }
            }
            .id(choice)
            .frame(maxWidth: .infinity).frame(height: 180)
            .background(ink.paper, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(ink.line))
            Text("明文只写入本次私有临时目录，核对后立即清理。不附会话标题、来源网址、图片、后记或废纸篓内容。导出文件不能用于恢复资料库。")
                .font(.system(size: 12)).foregroundStyle(ink.secondary).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                if let result {
                    Label(result, systemImage: failed ? "exclamationmark.triangle" : "checkmark.circle")
                        .font(.system(size: 12)).foregroundStyle(failed ? ink.error : ink.accent)
                }
                Spacer(minLength: 0)
                Button("关闭") { dismiss() }.buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
                Button("校验临时文件") {
                    guard let document, document.choice == choice else { return }
                    do {
                        let bytes = try model.verifyExport(document, for: request)
                        failed = false
                        result = "\(bytes) 字节一致，已清理文件"
                    } catch {
                        failed = true
                        result = "未能完成校验，请重新预览。"
                    }
                }.buttonStyle(ActionStyle(primary: true)).disabled(document == nil)
            }.frame(height: 34)
        }
        .padding(22).frame(width: 548).background(ink.chrome).foregroundStyle(ink.text).tint(ink.accent)
        .onChange(of: choice) { _, _ in result = nil }
    }

    private var controls: some View {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
            GridRow {
                Text("导出对象")
                Picker("导出对象", selection: $choice.target) {
                    if let key = request.current { Text("当前会话 · " + key.site).tag(ExportTarget.conversation(key)) }
                    ForEach(model.exportSites, id: \.self) { site in
                        Text(site.rawValue + " 的全部可见会话").tag(ExportTarget.site(site))
                    }
                    Text("当前空间的全部可见会话").tag(ExportTarget.visible)
                }.labelsHidden()
            }
            GridRow {
                Text("包含内容")
                Picker("包含内容", selection: $choice.role) {
                    ForEach(ExportRole.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
            }
            GridRow {
                Text("文件格式")
                Picker("文件格式", selection: $choice.format) {
                    ForEach(ExportFormat.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
            }
        }
    }
}

struct TrashSheet: View {
    let model: Workbench
    @Environment(\.ink) private var ink
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("本机废纸篓").font(.system(size: 16, weight: .semibold))
                Spacer()
                Text("合成演练").font(.callout).foregroundStyle(ink.secondary)
            }
            if model.trashItems.isEmpty {
                QuietState(icon: "trash", heading: "废纸篓是空的", detail: "移除的示例回答和会话会暂时留在这里。")
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.trashItems) { item in
                            row(item)
                            if item.id != model.trashItems.last?.id { Divider() }
                        }
                    }
                }.frame(height: 210)
            }
            Text("恢复会话会保留原顺序，另行移除的回答需要单独恢复。不会自动开启记录或补录网页历史。")
                .fixedSize(horizontal: false, vertical: true).font(.system(size: 12))
                .lineSpacing(3).foregroundStyle(ink.secondary)
            HStack {
                Spacer()
                Button("完成") { dismiss() }.buttonStyle(ActionStyle(primary: true)).keyboardShortcut(.defaultAction)
            }
        }
        .frame(width: 460).padding(22).background(ink.chrome).foregroundStyle(ink.text)
        .onExitCommand { dismiss() }
    }

    private func row(_ item: TrashItem) -> some View {
        HStack(spacing: 12) {
            ServiceMark(name: item.target.key.site, size: 18)
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: model.trashLabel(item)).fontWeight(.medium).lineLimit(2)
                switch item.target {
                case .answer: Text("单条回答").font(.caption).foregroundStyle(ink.secondary)
                case .conversation: Text("整段会话 · \(item.count) 轮").font(.caption).foregroundStyle(ink.secondary)
                }
            }
            Spacer(minLength: 0)
            Button("恢复") { model.restore(item) }.buttonStyle(ActionStyle())
                .accessibilityLabel("恢复 " + model.trashLabel(item))
        }
        .frame(minHeight: 60).padding(.horizontal, 12).padding(.vertical, 4)
        .background(ink.paper)
    }
}

struct RemovalConfirmation: ViewModifier {
    @Bindable var model: Workbench

    func body(content: Content) -> some View {
        let request = model.requestRemoval
        let answer: Bool
        if case .answer = request?.target { answer = true } else { answer = false }
        return content.alert(answer ? "仅移除这条回答？" : "把这段会话移到废纸篓？",
                             isPresented: Binding(get: { model.requestRemoval != nil },
                                                  set: { if !$0 { model.requestRemoval = nil } }),
                             presenting: request) { ticket in
            Button("取消", role: .cancel) {}
            Button(answer ? "移除回答" : "移到废纸篓", role: .destructive) { model.confirmRemoval(ticket) }
        } message: { ticket in
            if answer {
                Text("原提问和后记会保留。回答将从搜索、精选、对比和回顾中撤下，可在本机示例废纸篓恢复。")
            } else {
                Text("\(ticket.target.key.site) 的 \(ticket.count) 轮示例对话将从本机检索、精选、对比和回顾中撤下。后记和网页内容不变。可从本机示例废纸篓恢复。")
            }
        }
    }
}
