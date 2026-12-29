import WebKit

/// Only the Tests bundle can drive these synthetic events. Never target a live web view.
func sampleSubmit(_ prompt: String, to tab: BrowserTab) async throws {
    guard let page = tab.sample, page.allows(tab.view, fixture: page.context.conversation.remote),
          !tab.view.configuration.websiteDataStore.isPersistent else { throw WorkspaceFailure.missingTab }
    let sent = try await tab.view.callAsyncJavaScript("""
        const editor = document.querySelector('[data-composer]');
        const send = document.querySelector('[data-testid=send-button]');
        if (!editor || !send) return false;
        if (editor.isContentEditable) editor.textContent = prompt; else editor.value = prompt;
        send.click();
        return true;
        """, arguments: ["prompt": prompt], in: nil, contentWorld: .page)
    guard sent as? Bool == true else { throw WorkspaceFailure.timeout }
}

func hasListener(_ tab: BrowserTab) async throws -> Bool {
    guard tab.sample != nil, tab.view.url?.absoluteString == "about:blank" else { throw WorkspaceFailure.missingTab }
    return try await tab.view.callAsyncJavaScript("return !!globalThis.__amberKeeperLive", arguments: [:],
                                                   in: nil, contentWorld: .defaultClient) as? Bool == true
}

func checkRecording() async throws {
    let model = try Bookshop.make(empty: true)
    defer { model.close() }
    let center = model.recording
    let rule = center[.chatGPT]
    let a = try await opened(.chatGPT, in: model)
    let c = try await opened(.claude, in: model)
    try require(center.all.allSatisfy { $0.choice == .off && $0.effective == .off } && model.history.rows.isEmpty,
                "U01 empty startup has neither grants nor local records")
    let draft = rule.edit
    try require(a.rule === rule && a.rule?.edit == draft && draft.choice == .off && a.scope == .off,
                "U01 settings and source read the same one-owner rule, dismissing an edit changes nothing")
    try await sampleSubmit("只留在网页", to: a)
    try require(try await !hasListener(a) && model.history.rows.isEmpty, "U01 off installs no listener and receives no local submission")
    try require(rule.confirm(.questions, editing: draft) && !rule.confirm(.full, editing: draft),
                "U01 only a current confirmation can change the rule")
    try await awaitSample { try await hasListener(a) }
    try await awaitSample { try await a.view.evaluateJavaScript("!!document.querySelector('[data-testid=send-button]')") as? Bool == true }
    try await sampleSubmit("  只存提问\n  e\u{301}  ", to: a)
    try await awaitSample { !model.history.rows.isEmpty }
    let question = model.history.rows[0]
    try require(question.prompt.utf8.elementsEqual("  只存提问\n  e\u{301}  ".utf8) && question.state == "question" &&
                question.answer == nil && a.rule?.choice == .questions && c.scope == .off && a.result == .question,
                "U01 prompt-only keeps exact bytes and no reply, independent of other profiles and earlier web activity")
    let claude = center[.claude]
    try require(claude.confirm(.curated, editing: claude.edit), "U01 source confirmation selects curated capture")
    try await awaitSample { try await hasListener(c) }
    try await sampleSubmit("选留候选", to: c)
    try await awaitSample { c.selection != nil }
    let id = c.selection?.id
    try require(model.history.rows.count == 2 && model.history.rows.allSatisfy { $0.answer == nil } &&
                model.history.hits("第一张邀请函", site: nil, savedOnly: false, scope: .all).isEmpty,
                "U01 unselected candidate cannot enter the local history or search")
    let excluded = try c.sample!.library.preview(.init(target: .visible, role: .answers, format: .jsonl))
    try require(excluded == nil, "U05 neither a prompt-only answer nor an unselected candidate can enter an actual export")
    claude.pause()
    try require(claude.paused && claude.choice == .curated && c.scope == .off && c.selection == nil,
                "U02 single pause immediately withdraws the candidate without changing the choice")
    try await awaitSample { try await !hasListener(c) }
    if let id { await c.keep(id) }
    try require(model.history.rows[0].answer == nil, "U02 a late approval cannot keep a withdrawn reply")
    try require(rule.confirm(.full, editing: rule.edit), "U01 explicit full text applies to future submissions")
    try await awaitSample { try await hasListener(a) }
    try await sampleSubmit("生成时暂停", to: a)
    try await awaitSample { model.history.rows.first?.state == "partial" }
    let partial = model.history.rows[0]
    let old = a.sample!.context
    center.pauseAll()
    let plan = center.resumePlan
    try require(a.scope == .off && a.result == .fragment && rule.choice == .full &&
                plan.entries.map(\.site) == [.chatGPT] && !a.sample!.library.isCurrent(old),
                "U02 global pause keeps the fragment but immediately expires the old grant, excluding individually paused C")
    try await awaitSample { try await !hasListener(a) }
    try await sampleSubmit("暂停期间的提问", to: c)
    center.resume(plan)
    try await awaitSample { try await hasListener(a) }
    try require(a.scope == .full && claude.paused && c.scope == .off && !center.paused,
                "U02 resumption reauthorizes only the reviewed, still eligible sites")
    try await awaitSample { try await a.view.evaluateJavaScript("!!document.querySelector('[data-testid=send-button]')") as? Bool == true }
    try await sampleSubmit("已恢复的新一轮", to: a)
    try await awaitSample { model.history.rows.first?.state == "complete" }
    try require(model.history.rows.count == 4 && model.history.rows[1] == partial &&
                !model.history.rows.contains(where: { $0.prompt == "暂停期间的提问" }) &&
                model.history.rows.first?.answer == "周六，来海边翻一页。" && a.result == .complete,
                "U02 no backfill or delayed final replaces a partial answer after resume")
    center.pauseAll()
    let stale = center.resumePlan
    guard let page = a.sample else { throw WorkspaceFailure.missingTab }
    _ = try page.library.identify(page.context, evidence: nil)
    center.resume(stale)
    try require(a.scope == .off && rule.block == .identity && !rule.confirm(.full, editing: rule.edit) && c.scope == .off,
                "U02 identity loss between review and confirmation cannot revive the old grant")
    let fresh = try Bookshop.make(empty: true)
    defer { fresh.close() }
    try require(fresh.recording.all.allSatisfy { $0.choice == .off }, "U01 no rule survives an independent fresh launch")
}

func checkRecordingFault() async throws {
    let model = try Bookshop.make(empty: true, allowCapture: { false })
    defer { model.close() }
    let tab = try await opened(.claude, in: model)
    let rule = model.recording[.claude]
    _ = rule.confirm(.full, editing: rule.edit)
    try await awaitSample { try await hasListener(tab) }
    try await sampleSubmit("合成写入失败", to: tab)
    try await awaitSample { rule.block == .write }
    model.recording.pauseAll()
    let empty = model.recording.resumePlan
    model.recording.resume(empty)
    try require(empty.entries.isEmpty && tab.scope == .off && rule.block == .write && rule.choice == .full &&
                model.history.rows.isEmpty && tab.selection == nil,
                "U02 failed capture takes priority over success and survives global pause and release")
}

func checkRecordingOwners() throws {
    let f = AccountSample()
    let library = try f.library()
    let model = Workbench(isolated: library)
    defer { model.close() }
    let center = model.recording
    let a = center[.chatGPT], c = center[.claude]
    try require(a.confirm(.questions, editing: a.edit) && c.confirm(.full, editing: c.edit),
                "U01 two authorized synthetic owners can make different choices")
    let stale = a.edit
    try library.select(f.b.key)
    let b = center[.chatGPT]
    try require(b !== a && b.choice == .off && b.profile == f.b.key && c === center[.claude] &&
                !a.confirm(.full, editing: stale) && !b.confirm(.full, editing: stale),
                "U01 changing profiles neither inherits nor accepts a previous owner's confirmation")
    b.confirm(.curated, editing: b.edit)
    try library.select(f.a.key)
    let again = center[.chatGPT]
    center.pauseAll()
    let review = center.resumePlan
    try require(again.choice == .questions && again.block == .document && review.entries.map(\.site) == [.claude],
                "U02 returning to A remembers the choice, never the grant")
    center.resume(review)
    center.pauseAll()
    center.resume(review)
    try require(center.paused, "U02 an earlier confirmation cannot release a later pause")
    library.lock()
    try require(center.all.allSatisfy { $0.choice == .off && $0.effective == .off },
                "U02 locking the space withdraws choices and pending authorizations")
    let ordinary = RecordingCenter()
    let unopened = ordinary[.deepSeek]
    unopened.confirm(.full, editing: unopened.edit)
    ordinary.pauseAll()
    try require(unopened.block == .document && unopened.effective == .off && ordinary.resumePlan.entries.isEmpty,
                "U01 an unopened unlinked development site never gains permission from a preference")
}

func checkIdleObservation() async throws {
    let model = try Bookshop.make(empty: true)
    defer { model.close() }
    let a = try await opened(.chatGPT, in: model)
    let rule = model.recording[.chatGPT]
    let old = rule.edit
    rule.documentWillChange()
    try require(!rule.confirm(.full, editing: old) && rule.effective == .off,
                "U02 even a previously off document cannot transfer an open confirmation across navigation")
    try require(rule.confirm(.questions, editing: rule.edit), "Idle test explicitly grants input-only observation")
    func waiting() async throws -> Bool {
        let value = try await a.view.callAsyncJavaScript(
            "return typeof globalThis.__amberKeeperLive?.wake === 'function'", arguments: [:], in: nil,
            contentWorld: .defaultClient)
        return value as? Bool == true
    }
    try await awaitSample { try await waiting() }
    try await sampleSubmit("空闲后第一句", to: a)
    try await awaitSample { model.history.rows.count == 1 }
    try require(model.history.rows[0].state == "question" && model.history.rows[0].prompt == "空闲后第一句" &&
                model.history.rows[0].answer == nil, "An idle listener wakes on the next confirmed submission without reading its answer")
    try await awaitSample { try await waiting() }
    rule.pause()
    try await awaitSample { try await !hasListener(a) }
    try require(try await !waiting() && rule.effective == .off && a.selection == nil,
                "A pause aborts the idle wait and removes its listener immediately")
    try await awaitSample { try await a.view.evaluateJavaScript("!!document.querySelector('[data-testid=send-button]')") as? Bool == true }
    try await sampleSubmit("暂停不记录", to: a)
    rule.resume()
    try await awaitSample { try await waiting() }
    try require(model.history.rows.count == 1 && model.history.rows[0].prompt == "空闲后第一句",
                "Re-arming a fresh idle listener never replays the paused interval")
    model.close()
    try await awaitSample { try await !hasListener(a) }
}

/// An idle timeout must immediately re-arm the listener. Sleeping the active
/// generation interval here would leave an avoidable gap after every timeout.
func checkIdleRenewal(_ rules: SiteRules) async throws {
    let fixture = AccountSample()
    let library = try fixture.library()
    defer { library.lock() }
    let host = try AccountPage(isolated: library, profile: fixture.a, url: Site.chatGPT.conversationURL("shared")!,
                               evidence: fixture.a.principal)
    host.view.loadHTMLString("<main></main><textarea id='prompt-textarea'></textarea>", baseURL: nil)
    try await awaitSample { host.allows(host.view, fixture: "shared") }
    let authorized = try host.authorizing(.questions)
    let observer = try LiveRecorder(page: authorized, rules: rules)
    defer { observer.stop() }
    _ = try await observer.poll(host.view, fixture: "shared", waitWhenIdle: true)
    let first = observer.awakened
    _ = try await observer.poll(host.view, fixture: "shared", waitWhenIdle: true)
    try require(observer.awakened && first && observer.receipt == nil,
                "Initial installation and an idle deadline both request prompt re-arming without recording anything")
    _ = try await host.view.evaluateJavaScript("""
        const box = document.querySelector('textarea');
        box.value = '刚刚到期';
        box.dispatchEvent(new KeyboardEvent('keydown', {key:'Enter', bubbles:true}));
        box.value = '';
        document.querySelector('main').innerHTML = '<div data-turn="user">刚刚到期</div>';
        true
        """)
    _ = try await observer.poll(host.view, fixture: "shared", waitWhenIdle: true)
    try require(observer.receipt == .question && library.history.rows.first?.prompt == "刚刚到期" &&
                library.history.rows.first?.answer == nil, "A submission immediately after lease renewal is still attributed once")
}
