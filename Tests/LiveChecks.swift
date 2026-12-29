import WebKit

func checkNewQuestions(rules: SiteRules) async throws {
    func expect(_ ok: Bool, _ label: String) throws {
        guard ok else { throw NSError(domain: label, code: 1) }
        print("PASS", label)
    }

    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let url = directory.appending(path: "Records.sqlite")
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try RecordStore.create(at: url)
    let prompt = "  晚安 \(UUID().uuidString)\n\n    print(\"☕\")"
    let answer = "答复 \(UUID().uuidString)\n包含标点。"
    try expect(Site.claude.permits(URL(string: "https://claude.ai/chat/test-1")!)
               && !Site.claude.permits(URL(string: "https://claude.ai/new")!)
               && !Site.claude.permits(URL(string: "https://claude.ai/settings/profile")!)
               && !Site.claude.permits(URL(string: "https://claude.ai/chat/test-1/shared")!)
               && !Site.claude.permits(URL(string: "https://claude.ai.invalid/chat/test-1")!),
               "Claude conversation route excludes composer, settings and other origins")
    for site in Site.allCases {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 900, height: 680), configuration: config)
        let composer = site == .claude
            ? #"<div class="ProseMirror" contenteditable="true"></div>"#
            : #"<textarea id="prompt-textarea"></textarea>"#
        view.loadHTMLString("""
            <body><main></main><form>\(composer)
            <button type="button" aria-label="Send message">Send</button></form></body>
            """, baseURL: nil)
        let deadline = ContinuousClock.now + .seconds(6)
        while view.isLoading && .now < deadline { try await Task.sleep(for: .milliseconds(30)) }
        let recorder = try LiveRecorder(site: site, rules: rules, store: store)
        let count = try store.list().count
        func run(_ action: String) async throws {
            _ = try await view.callAsyncJavaScript("""
                const editor = document.querySelector("textarea,.ProseMirror"), main = document.querySelector("main");
                const chat = site === "ChatGPT", claude = site === "Claude";
                function write(text) {
                    if (!claude) { editor.value = text; return; }
                    editor.replaceChildren();
                    for (const line of text.split("\\n")) {
                        const p = editor.appendChild(document.createElement("p"));
                        p.style.whiteSpace = "pre-wrap";
                        if (line) p.textContent = line;
                        else p.appendChild(document.createElement("br"));
                    }
                }
                function add(user, value) {
                    const article = main.appendChild(document.createElement("article"));
                    const row = article.appendChild(document.createElement("div"));
                    if (chat) row.dataset.messageAuthorRole = user ? "user" : "assistant";
                    else if (claude) {
                        if (user) row.dataset.testid = "user-message";
                        else row.dataset.isStreaming = "false";
                    } else row.className = "ds-message";
                    const pre = row.appendChild(document.createElement("pre"));
                    if (!user) pre.className = "markdown ds-markdown font-claude-response";
                    pre.textContent = value;
                }
                switch (action) {
                case "history":
                    main.replaceChildren();
                    add(true, prompt);
                    add(false, answer);
                    break;
                case "extra": add(true, prompt); add(false, "extra"); break;
                case "hideFirst":
                    main.firstChild.remove();
                    main.firstChild.remove();
                    break;
                case "orphan": main.firstChild.remove(); break;
                case "prepend":
                    const first = main.firstChild, prior = first.nextSibling;
                    main.prepend(first.cloneNode(true), prior.cloneNode(true));
                    break;
                case "onlyReply":
                    while (main.childElementCount > 1) main.firstChild.remove();
                    break;
                case "edit":
                    main.lastChild.querySelector("pre").textContent = answer + " ";
                    break;
                case "indent":
                    main.firstChild.querySelector("pre").textContent = prompt.slice(1);
                    break;
                case "prefix":
                    main.firstChild.firstElementChild.prepend("说明");
                    break;
                case "conceal":
                    main.firstChild.querySelector("pre").setAttribute("aria-hidden", "true");
                    break;
                case "old":
                    add(true, "old"); add(false, "old reply");
                    main.lastChild.appendChild(document.createElement("button")).setAttribute("aria-label","Read aloud");
                    break;
                case "draft": write(prompt); break;
                case "send":
                    editor.dispatchEvent(new KeyboardEvent("keydown", {key:"Enter", bubbles:true}));
                    break;
                case "attachment":
                    const form = document.querySelector("form");
                    const submit = form.querySelector("button");
                    submit.insertAdjacentHTML("beforebegin", '<div role="button" class="ds-icon-button">+</div>');
                    if (site === "DeepSeek") submit.outerHTML = '<div role="button" class="ds-icon-button">↑</div>';
                    form.querySelector("div").click();
                    write("");
                    add(true, prompt);
                    break;
                case "icon":
                case "stop":
                    const icon = document.querySelector("form").lastChild;
                    icon.dispatchEvent(new PointerEvent("pointerdown", {bubbles:true}));
                    icon.click();
                    break;
                case "redraw":
                    write("");
                    const old = main.lastChild.previousElementSibling;
                    old.replaceWith(old.cloneNode(true));
                    break;
                case "streaming":
                    main.lastChild.querySelector("pre").parentElement.dataset.isStreaming = "true";
                    break;
                case "settled":
                    const oldReply = main.lastChild.previousElementSibling.querySelector("pre").parentElement;
                    if (claude) oldReply.dataset.isStreaming = "false";
                    else oldReply.removeAttribute("data-is-streaming");
                    break;
                case "busy":
                    document.querySelector("form").lastChild.setAttribute("aria-label", "停止生成");
                    break;
                case "idle":
                    document.querySelector("form").lastChild.removeAttribute("aria-label");
                    break;
                case "remount":
                    if (chat || claude) main.lastChild.replaceWith(main.lastChild.cloneNode(true));
                    break;
                case "thinking":
                    const thought = main.appendChild(document.createElement("div"));
                    if (claude) thought.dataset.isStreaming = "true";
                    thought.className = "ds-message";
                    thought.dataset.messageAuthorRole = "assistant";
                    thought.innerHTML = '<div class="ds-think-content"><div class="ds-markdown markdown">Hidden</div></div>';
                    break;
                case "posted": add(true, prompt); write(""); break;
                case "partial":
                    const partial = main.lastChild.appendChild(document.createElement("pre"));
                    partial.className = "markdown ds-markdown font-claude-response";
                    partial.textContent = answer.slice(0,8);
                    break;
                case "finish":
                    const formal = main.lastChild.querySelector("pre");
                    formal.textContent = answer;
                    formal.insertAdjacentHTML("beforeend", '<span data-testid="reasoning">skip</span><span data-message-author-role="tool">skip</span>');
                    if (claude) main.lastChild.dataset.isStreaming = "false";
                    else if (chat) main.lastChild.appendChild(document.createElement("button")).setAttribute("aria-label","Read aloud");
                    else {
                        const group = document.createElement("section");
                        main.lastChild.replaceWith(group);
                        group.appendChild(formal.parentElement);
                        group.appendChild(document.createElement("div")).setAttribute("aria-label", "Usage cost");
                        group.lastChild.textContent = "Cost";
                    }
                    break;
                }
                return true;
                """, arguments: ["site":site.rawValue, "action":action, "prompt":prompt, "answer":answer],
                in: nil, contentWorld: .page)
        }
        func observe() async throws { _ = try await recorder.poll(view, fixture: "conversation") }

        try await run("old")
        try await observe()
        try await run("draft")
        try await run("attachment")
        try await observe()
        try expect(try store.list().count == count, "Attachment click and old turn ignored")
        try await run("draft")
        try await observe()
        try await run("send")
        try await observe()
        try expect(try store.list().count == count, "\(site) no history, drafts or unconfirmed gestures")
        try await run("posted")
        try await observe()
        let posted = try store.list().first
        try expect(posted?.prompt == prompt && posted?.state == "pending", "\(site) new arbitrary prompt committed")
        try await run("remount")
        try await run("thinking")
        try await observe()
        try expect(try store.list().first?.answer == nil, "Thinking is not an answer")
        try await run("partial")
        try await observe()
        try expect(try store.list().first?.state == "partial", "\(site) incomplete stream stays partial")
        try await run("finish")
        try await observe()
        try await Task.sleep(for: .milliseconds(1350))
        try await observe()
        try await observe()
        let reopened = try RecordStore(url: url).list()
        try expect(reopened.count == count + 1 && reopened.first?.answer == answer &&
                   reopened.first?.state == "complete", "\(site) full answer round trip without duplication")
        try await run("draft")
        try await run("icon")
        try await run("redraw")
        try await observe()
        try expect(try store.list().count == count + 1, "\(site) cloned older bubble cannot confirm a repeated prompt")
        try await run("posted")
        try await observe()
        try expect(try store.list().count == count + 2, "\(site) identical resubmission kept")
        try await run("thinking")
        try await run("partial")
        try await observe()
        try await run("finish")
        try await run("streaming")
        try await run("draft")
        try await run("send")
        try await run("posted")
        try await run("busy")
        try await observe()
        let rapid = try store.list()
        try expect(rapid.count == count + 3 && rapid[0].state == "pending" && rapid[1].state == "partial",
                   "\(site) fast follow-up saved without prematurely finalizing the prior turn")
        try await Task.sleep(for: .milliseconds(1350))
        try await observe()
        try expect(try store.list()[1].state == "partial", "\(site) previous reply is still streaming")
        try await run("settled")
        try await run("thinking")
        try await run("partial")
        try await run("finish")
        try await observe()
        try await Task.sleep(for: .milliseconds(1350))
        try await observe()
        let finished = try store.list()
        try expect(finished[1].id == rapid[1].id && finished[1].state == "complete" && finished[1].answer == answer,
                   "\(site) preceding tail confirmed while the follow-up is generating")
        try expect(finished.first?.state == "partial", "\(site) busy role button overrides completion controls")
        if site == .deepSeek { try await run("idle") }
        try await run("stop")
        try await run("idle")
        try await observe()
        try await Task.sleep(for: .milliseconds(1350))
        try await observe()
        try expect(try store.list().first?.state == "partial", "\(site) stopped reply never finalized")
        try await run("draft")
        try await run("send")
        try await run("posted")
        if site != .deepSeek { try await run("busy") }
        try await run("stop")
        try await run("idle")
        try await run("thinking")
        try await run("partial")
        try await run("finish")
        try await observe()
        try await Task.sleep(for: .milliseconds(1350))
        try await observe()
        let immediate = try store.list()
        try expect(immediate.count == count + 4 && immediate.first?.state == "partial",
                   "\(site) stop before the first poll belongs to the newly posted turn")
        recorder.stop()
        try await run("draft")
        try await run("send")
        try await run("posted")
        try await observe()
        try expect(try store.list().count == count + 4, "Disabled interval cannot become a new local turn")
        recorder.stop()
        let duplicate = try LiveRecorder(site: site, rules: rules, store: store)
        _ = try await duplicate.poll(view, fixture: "conversation")
        try expect(try store.list().first?.state == "partial", "Ambiguous repeated prompt never repaired by position")
        duplicate.stop()

        let previous = LocalTurn(id: UUID().uuidString, site: site.rawValue, conversation: "recover",
                                 prompt: "old", answer: nil, state: "pending")
        try store.save(previous)
        let repair = try LiveRecorder(site: site, rules: rules, store: store)
        _ = try await repair.poll(view, fixture: "recover")
        try await Task.sleep(for: .milliseconds(1300))
        _ = try await repair.poll(view, fixture: "recover")
        let recovered = try store.list()
        try expect(recovered.first?.id == previous.id && recovered.first?.answer == nil
                   && recovered.count == count + 5, "Reopening never attaches an old answer by text alone")
        repair.stop()

        let snapshot = try store.list()
        func compare(_ id: String?) async throws -> PageComparison? {
            try await PageComparison.read(view, site: site, rules: rules, store: store, fixture: id)
        }
        try await run("history")
        let isolated = LocalTurn(id: UUID().uuidString, site: site.rawValue, conversation: "verify",
                                 prompt: prompt, answer: answer, state: "complete")
        try store.save(isolated)
        let blocked = try await compare(nil)
        try expect(blocked == nil, "\(site) history checks reject unapproved URLs")
        let exact = try await compare("verify")
        if exact?.matches != true || exact?.saved != 1 {
            // This view only contains the two synthetic <pre> elements created above.
            // Distinguish document structure from rendering and comparison failures.
            // Report counts and booleans, never identifiers, message text or raw bytes.
            if let exact {
                print("Synthetic comparison", site.rawValue, "visible", exact.visible, "saved", exact.saved,
                      "prompt matches", exact.prompts, "answer matches", exact.answers, "complete", exact.complete,
                      "busy", exact.pending, "ambiguous", exact.ambiguous, "questions only", exact.questionsOnly)
            }
            if view.url?.absoluteString == "about:blank" {
                let measurements = try await view.callAsyncJavaScript("""
                    const encoder = new TextEncoder();
                    const bytes = s => encoder.encode(s).length;
                    return [...document.querySelectorAll("main article > div > pre")].map(pre => {
                        const source = pre.textContent, inner = pre.innerText, outer = pre.parentElement.innerText;
                        return [bytes(source), bytes(inner), bytes(outer), +(source === inner), +(source === outer)];
                    });
                    """, arguments: [:], in: nil, contentWorld: .defaultClient)
                print("Synthetic source, pre, parent byte counts and equality", measurements as? [[Int]] ?? [])
            }
        }
        try expect(exact?.matches == true && exact?.saved == 1, "\(site) current conversation exact UTF-8")
        // WebKit versions can disagree on the boundary of a block inside its
        // parent. Reproduce the discrepancy in the isolated synthetic view
        // without touching the rendered text, the saved turn or WebKit itself.
        let boundary = try await view.callAsyncJavaScript("""
            if (location.href !== "about:blank") return false;
            const pre = document.querySelector("main article:first-child > div > pre");
            const wrapper = pre.parentElement;
            Object.defineProperty(wrapper, "innerText", {value: pre.innerText + "\\n"});
            return wrapper.innerText.length === pre.innerText.length + 1;
            """, arguments: [:], in: nil, contentWorld: .defaultClient)
        let wrapped = try await compare("verify")
        try expect(boundary as? Bool == true && wrapped?.matches == true,
                   "\(site) a lone preformatted message excludes its parent's layout break")
        try await run("history")
        try await run("indent")
        let lessIndent = try await compare("verify")
        try expect(lessIndent?.prompts == 0 && lessIndent?.answers == 1 && lessIndent?.matches == false,
                   "\(site) history comparison detects one missing leading space")
        try await run("history")
        try await run("prefix")
        let prefixed = try await compare("verify")
        try expect(prefixed?.prompts == 0 && prefixed?.answers == 1 && prefixed?.matches == false,
                   "\(site) visible text next to a preformatted block remains significant")
        try await run("history")
        try await run("conceal")
        let concealed = try await compare("verify")
        try expect(concealed?.ambiguous == true && concealed?.prompts == 0 && concealed?.matches == false,
                   "\(site) a hidden preformatted block cannot verify a prompt")
        try await run("history")
        let fragmentTurn = LocalTurn(id: UUID().uuidString, site: site.rawValue, conversation: "stopped",
                                     prompt: prompt, answer: answer, state: "partial")
        try store.save(fragmentTurn)
        let stopped = try await compare("stopped")
        try expect(stopped?.matches == false && stopped?.title == "本页文字一致，含未完成回答",
                   "\(site) matching partial text is not a completed answer")
        try await run("busy")
        let busy = try await compare("verify")
        try expect(busy?.matches == false && busy?.pending == true, "\(site) history check rejects an active stream")
        try await run("idle")
        try await run("edit")
        let changed = try await compare("verify")
        try expect(changed?.prompts == 1 && changed?.answers == 0 && changed?.matches == false,
                   "\(site) history comparison detects an extra space")
        try await run("extra")
        let longer = try await compare("verify")
        try expect(longer?.visible == 2 && longer?.saved == 1 && longer?.matches == false,
                   "\(site) additional repeated question cannot match a shorter history")
        let other = try await compare("elsewhere")
        try expect(other?.saved == 0 && other?.matches == false, "\(site) no comparison across conversations")
        try expect(try store.list() == [fragmentTurn, isolated] + snapshot, "\(site) history inspection never writes")

        let tail = LocalTurn(id: UUID().uuidString, site: site.rawValue, conversation: "verify",
                             prompt: prompt, answer: "extra", state: "complete")
        try store.save(tail)
        try await run("orphan")
        let fragment = try await compare("verify")
        try expect(fragment?.verifiedRange == 2...2 && fragment?.matches == false,
                   "\(site) visible suffix verifies only the matching local range")
        try store.save(LocalTurn(id: UUID().uuidString, site: site.rawValue, conversation: "verify",
                                 prompt: prompt, answer: "extra", state: "complete"))
        let uncertain = try await compare("verify")
        try expect(uncertain?.verifiedRange == nil && uncertain?.matches == false,
                   "\(site) repeated identical pairs cannot establish a unique range")
        try await run("history")
        try await run("extra")

        // Some providers evict the oldest DOM rows as the answer grows.
        // A repeated prompt alone is ambiguous. Keep the preceding reply mounted.
        let sliding = try LiveRecorder(site: site, rules: rules, store: store)
        func sampleWindow() async throws { _ = try await sliding.poll(view, fixture: "window") }
        func windowRows() throws -> [LocalTurn] { try store.list(in: (site.rawValue, "window")) }
        try await sampleWindow()
        try await run("draft")
        try await run("send")
        try await run("hideFirst")
        try await run("posted")
        try await run("thinking")
        try await run("partial")
        try await sampleWindow()
        let started = try windowRows()
        try expect(started.count == 1 && started[0].state == "partial" && started[0].prompt == prompt,
                   "\(site) same prompt with unchanged visible count follows the previous answer")
        try await run("onlyReply")
        try await run("finish")
        try await sampleWindow()
        try await Task.sleep(for: .milliseconds(1350))
        try await sampleWindow()
        let ended = try windowRows()
        try expect(ended.count == 1 && ended[0].id == started[0].id && ended[0].state == "complete" &&
                   ended[0].answer == answer, "\(site) keep the known reply when its question scrolls out")
        try await run("history")
        try await run("draft")
        try await run("send")
        try await run("redraw")
        try await run("prepend")
        try await sampleWindow()
        try expect(try windowRows() == ended, "\(site) loading earlier rows cannot confirm a cloned old prompt")
        sliding.stop()

        let active = try LiveRecorder(site: site, rules: rules, store: store)
        func observeActive() async throws { _ = try await active.poll(view, fixture: "active") }
        try await run("history")
        try await observeActive()
        try await run("draft")
        try await run("send")
        try await run("posted")
        try await run("thinking")
        try await run("partial")
        try await observeActive()
        try await run("draft")
        try await run("send")
        try await run("finish")
        try await observeActive()
        _ = try await view.callAsyncJavaScript("""
            globalThis.__amberKeeperLive.candidate.at = 0;
            return true;
            """, arguments: [:], in: nil, contentWorld: .defaultClient)
        try await Task.sleep(for: .milliseconds(1350))
        try await observeActive()
        let completed = try store.list(in: (site.rawValue, "active"))
        try expect(completed.count == 1 && completed[0].answer == answer && completed[0].state == "complete",
                   "\(site) unconfirmed gesture and timeout do not block a live answer")
        let destination = try await active.poll(view, fixture: "other")
        try expect(!destination.contains("漏记"), "\(site) submission warning stays in the originating conversation")
        active.stop()
    }
}

func checkStoppedObserver(_ rules: SiteRules) async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try RecordStore.create(at: directory.appending(path: "Records.sqlite"))
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    let view = WKWebView(frame: .zero, configuration: config)
    view.loadHTMLString("<main></main>", baseURL: nil)
    let deadline = ContinuousClock.now + .seconds(5)
    while view.isLoading && .now < deadline { try await Task.sleep(for: .milliseconds(25)) }
    let old = try LiveRecorder(site: .chatGPT, rules: rules, store: store)
    _ = try await old.poll(view, fixture: "shared")
    old.stop()
    let late = try await old.poll(view, fixture: "shared")
    let installed = try await view.callAsyncJavaScript("return !!globalThis.__amberKeeperLive",
        arguments: [:], in: nil, contentWorld: .defaultClient)
    try require(late == "未开启本地保存" && installed as? Bool == false, "I07 revoked observer cannot reinstall its listener")
}

func checkAccountEvents() async throws {
    let f = AccountSample()
    let library = try f.library()
    let model = Workbench(isolated: library)
    defer { model.close() }
    let url = Site.chatGPT.conversationURL("shared")!
    func connect(_ profile: AccountProfile) throws -> AccountLibrary.PageContext {
        let page = try library.attach(profile.key, environment: profile.dataStoreID,
                                      at: profile.key.site.conversationURL("shared")!, evidence: profile.principal)
        return try library.authorize(.full, on: page)
    }
    let first = try connect(f.a)
    let c = try connect(f.c)
    let event = UUID()
    let old = try library.submit(f.prompt, eventID: event, on: first)
    let replay = try library.submit(f.prompt, eventID: event, on: first)
    try require(old == replay && model.history.rows.count == 4 &&
                (try? library.submit(f.prompt.precomposedStringWithCanonicalMapping, eventID: event, on: first)) == nil,
                "I01 an event is idempotent only with its original context and exact prompt bytes")
    try library.receive("已存片段", complete: false, revision: 1, for: old)
    let partial = model.history.rows[0]
    let late = HeldResult()
    defer { late.release() }
    let delayed = Task {
        await late.holdFirst()
        return (try? library.receive("已存片段的迟到正文", complete: true, revision: 2, for: old)) != nil
    }
    try await late.waitUntilHeld()
    try library.select(f.b.key)
    let b = try connect(f.b)
    let before = model.history.rows
    try require(!library.isCurrent(first) && library.isCurrent(c) &&
                (try? library.submit(f.prompt, eventID: event, on: b)) == nil &&
                (try? library.receive("串号回执", complete: true, revision: 2, for: old)) == nil &&
                model.history.rows == before, "I03 an A callback and event replay cannot write through B")
    try library.select(f.a.key)
    let current = try connect(f.a)
    late.release()
    let written = await delayed.value
    try require(!written && model.history.rows[0] == partial && partial.state == "partial" &&
                current.viewID != first.viewID && current.bindingEpoch != first.bindingEpoch,
                "I03 A to B to A cannot revive a delayed final answer or replace a committed fragment")
    let next = try library.submit(f.prompt, eventID: UUID(), on: current)
    try require(next.turn != old.turn && next.answerVersion != old.answerVersion,
                "I03 a repeated question gets a new submission and answer version")
    model.currentSite = .claude
    model.page = .web
    try library.receive("甲的部分", complete: false, revision: 2, for: next)
    try require((try? library.receive("更早但更长的回执", complete: true, revision: 1, for: next)) == nil &&
                (try? library.receive("短", complete: true, revision: 3, for: next)) == nil,
                "I03 receipt ordering and progress cannot be inferred from length alone")
    try library.receive("甲的部分及尾段", complete: true, revision: 4, for: next)
    try require(model.page == .web && model.currentSite == .claude && model.history.rows[0].reference == next.turn &&
                model.history.rows[0].answer == "甲的部分及尾段" && library.isCurrent(c) &&
                (try? library.comparisonRows(in: c)) == [f.rows[4]],
                "I06 authorized A completes while C stays in front and C comparison stays local")
    let receipt = try library.submit(f.prompt, eventID: UUID(), on: current)
    let questions = try library.authorize(.questions, on: current)
    let promptOnly = try library.submit(f.prompt, eventID: UUID(), on: questions)
    let allowed = model.history.rows
    let restored = try library.authorize(.full, on: questions)
    try require((try? library.receive("越权正文", complete: true, revision: 1, for: promptOnly)) == nil &&
                (try? library.receive("迟到正文", complete: true, revision: 1, for: receipt)) == nil &&
                (try? library.submit(f.prompt, eventID: UUID(), on: current)) == nil &&
                model.history.rows == allowed && model.history.rows[0].answer == nil,
                "I07 neither downgrade nor upgrade retroactively permits an old write or body")
    model.toggleComparison(model.history.rows[0])
    try require(model.comparison.ids.isEmpty, "I07 question-only records cannot enter comparison")
    let fresh = try library.submit(f.prompt, eventID: UUID(), on: restored)
    try library.receive("新授权的回答", complete: true, revision: 1, for: fresh)
    try require(model.history.rows.first?.answer == "新授权的回答" &&
                (try? library.receive("覆盖完成正文", complete: true, revision: 2, for: fresh)) == nil,
                "I07 new authorization only accepts a new submission, completed versions are sealed")

    let link = f.rows[0].key
    try require(library.destination(link, on: restored) == url &&
                library.destination(f.rows[1].key, on: restored) == nil &&
                library.destination(f.rows[5].key, on: restored) == nil &&
                library.destination(ConversationKey(site: link.site, remote: link.remote), on: restored) == nil,
                "I05 resume checks the owned conversation, never the current site or an unlinked route")
    let uc = URL(string: "https://chatgpt.com/uc/shared")!
    let alternate = try library.navigate(restored, to: uc)
    let verifiedUC = try library.identify(alternate, evidence: f.a.principal)
    let captureUC = try library.authorize(.full, on: verifiedUC)
    let alternateSubmission = try library.submit("同号不同路由", eventID: UUID(), on: captureUC)
    try require((try? library.comparisonRows(in: captureUC).count) == 1 &&
                library.destination(alternateSubmission.turn.conversation, on: captureUC) == uc &&
                library.destination(link, on: captureUC) == url && !library.isCurrent(restored),
                "I05 ChatGPT /c/ and /uc/ use different threads and restore the original route")
    let unknown = try library.identify(captureUC, evidence: nil)
    try require(unknown.identity == .unknown && model.problem == unknown.identity.explanation &&
                library.destination(link, on: restored) == nil && library.destination(link, on: unknown) == nil &&
                (try? library.authorize(.curated, on: unknown)) == nil &&
                (try? library.comparisonRows(in: unknown)) == nil && !model.history.rows.isEmpty,
                "I05 unknown subject disables linkage and capture, with a reason and offline access")
    let wrongOrg = AccountPrincipal(subject: f.a.principal.subject, organization: UUID())
    let changed = try library.identify(unknown, evidence: wrongOrg)
    let wrongAccount = try library.identify(changed, evidence: f.b.principal)
    try require(changed.identity == .changed && wrongAccount.identity == .changed &&
                library.destination(link, on: wrongAccount) == nil && (try? library.authorize(.full, on: changed)) == nil,
                "I05 same URL with a different subject or organization never resumes the old conversation")
    let signedIn = try library.identify(wrongAccount, evidence: f.a.principal)
    let reloaded = try library.navigate(signedIn, to: url)
    try require(signedIn.policy == .off && signedIn.bindingEpoch != restored.bindingEpoch &&
                signedIn.viewID == reloaded.viewID && signedIn.document != reloaded.document &&
                reloaded.identity == .unknown && !library.isCurrent(signedIn) &&
                (try? library.identify(signedIn, evidence: f.a.principal)) == nil &&
                (try? library.attach(f.a.key, environment: f.b.dataStoreID, at: url, evidence: f.a.principal)) == nil,
                "I05 login, document and container are independent, stale proof cannot reauthorize")
    let verified = try library.identify(reloaded, evidence: f.a.principal)
    try require((try? library.navigate(verified, to: URL(string: "https://example.invalid/c/shared")!)) == nil &&
                !library.isCurrent(verified) && library.isCurrent(c), "I05 unsupported navigation revokes only its source")
    let cross = try library.submit("丙", eventID: UUID(), on: c)
    try library.unlock(f.work, selecting: [f.other.key])
    try require((try? library.receive("迟到", complete: true, revision: 1, for: cross)) == nil &&
                model.history.rows == [f.rows[5]], "I04 switching spaces revokes all channels even if local keys are reused")
}
