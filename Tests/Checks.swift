import WebKit

// Offline contract checks use WKWebView itself. Never navigate to a provider in CI.
func checkExamples(rules: SiteRules) async throws {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), configuration: config)
    let script = "document.body.innerHTML = markup; return true;"
    func render(_ site: Site, _ markup: String) async throws -> Reading {
        _ = try await view.callAsyncJavaScript(script, arguments: ["markup": markup], in: nil, contentWorld: .page)
        guard let reading = try await Reading.check(view, site: site, rules: rules, fixture: true) else {
            throw NSError(domain: "Missing fixture result", code: 1)
        }
        return reading
    }
    func expect(_ condition: Bool, _ label: String) throws {
        guard condition else { throw NSError(domain: label, code: 1) }
        print("PASS", label)
    }

    try expect(Site.chatGPT.profileID.uuidString == "96F6B454-D38F-4360-B2F9-34001D27FF24"
               && Site.claude.profileID.uuidString == "341DD31E-937D-415E-A0C4-80BE5ADC6E9F"
               && Site.deepSeek.profileID.uuidString == "FF94453B-4C99-4E0C-B5E1-3C988D48FCA8"
               && Set(Site.allCases.map(\.profileID)).count == 3, "Stable independent site profiles")
    view.loadHTMLString("<html><body>Ready</body></html>", baseURL: nil)
    let timeout = ContinuousClock.now + .seconds(5)
    while view.isLoading && .now < timeout { try await Task.sleep(for: .milliseconds(30)) }
    try expect(Site.chatGPT.permits(URL(string: "https://chatgpt.com/uc/example")!)
               && Site.chatGPT.permits(URL(string: "https://chatgpt.com/c/example")!)
               && !Site.chatGPT.permits(URL(string: "https://chatgpt.com/auth/login")!)
               && !Site.chatGPT.permits(URL(string: "https://chatgpt.com/c/example/other")!)
               && !Site.deepSeek.permits(URL(string: "https://chat.deepseek.com/sign_in")!),
               "ChatGPT guest and signed-in routes")
    let guest = try await render(.chatGPT, """
        <ol><li><h4 class="sr-only">You said:</h4><div>\(Sample.rounds[0].prompt)</div><button>Copy</button></li>
        <li><h4 class="sr-only">ChatGPT said:</h4><div aria-label="DIL content">\(Sample.rounds[0].answer)</div>
        <button aria-label="Copy response"></button></li></ol>
        """)
    try expect(guest.rows.count == 1 && guest.rows[0].qOK && guest.rows[0].aOK && guest.rows[0].ended,
               "Guest conversation list")
    let aria = try await render(.chatGPT, """
        <ol aria-label="Conversation"><li><div role="heading" aria-label="You said:"></div>
        <pre>\(Sample.rounds[1].prompt)</pre></li>
        <li><div role="heading" aria-label="ChatGPT said:"></div>
        <pre aria-label="DIL content">\(Sample.rounds[1].answer)</pre><button aria-label="Copy response"></button></li></ol>
        """)
    try expect(aria.rows.count == 1 && aria.rows[0].qOK && aria.rows[0].aOK, "Guest ARIA speaker labels")
    let code = try await render(.chatGPT, """
        <article><pre data-message-author-role="user">\(Sample.rounds[2].prompt)</pre></article>
        <article><div data-message-author-role="assistant"><button aria-label="Copy code"></button>
        <span>python</span><pre>\(Sample.rounds[2].answer)</pre></div><button aria-label="Copy response"></button></article>
        """)
    try expect(code.rows.first?.rawBytes == 64 && code.rows.first?.aBytes == 57 && code.rows.first?.aOK == true,
               "Code metadata does not change the source bytes")
    let signedIn = try await render(.chatGPT, """
        <article data-turn="user"><h5>You said:</h5><div style="display:contents">
          <div class="whitespace-pre-wrap" style="white-space:pre-wrap">\(Sample.rounds[1].prompt)</div>
        </div><button>Share prompt</button></article>
        <article data-turn="assistant"><h5>ChatGPT said:</h5>
          <pre class="markdown">\(Sample.rounds[1].answer)</pre><button aria-label="Read aloud"></button>
        </article>
        """)
    try expect(signedIn.rows.first?.qOK == true && signedIn.rows.first?.aOK == true, "Nested role and text wrapper")
    let assistantOnly = try await render(.chatGPT, """
        <article data-turn="assistant"><pre>\(Sample.rounds[1].prompt)</pre></article>
        """)
    try expect(assistantOnly.rows.isEmpty, "Assistant quoting a prompt is not a user turn")

    let deepPair = """
        <div class="ds-message"><pre>\(Sample.rounds[2].prompt)</pre></div>
        <div><div class="ds-message"><div class="ds-markdown">
        <div>python</div><div role="button">Copy</div><div role="button">Download</div>
        <pre>\(Sample.rounds[2].answer)</pre></div></div>
        """
    let toolbar = #"<div><button title="Read aloud"></button><button aria-label="Usage cost"></button></div>"#
    let deep = try await render(.deepSeek, deepPair + toolbar + "</div>")
    try expect(deep.rows.first?.aOK == true && deep.rows.first?.ended == true, "DeepSeek sibling actions and code")
    let streaming = try await render(.deepSeek, deepPair + toolbar + """
        </div><form><button aria-label="Stop generating"></button></form>
        """)
    try expect(streaming.pending && streaming.rows.first?.ended == false, "Stop control in form blocks completion")
    let separate = try await render(.deepSeek, deepPair + """
        </div><div><div class="ds-message">Different question</div>\(toolbar)</div>
        """)
    try expect(separate.rows.first?.ended == false, "Never borrow actions from the following turn")
    let extraText = try await render(.deepSeek, deepPair.replacingOccurrences(of: "<pre>def", with: "<p>intro</p><pre>def")
        + toolbar + "</div>")
    try expect(extraText.rows.first?.aOK == false, "Keep prose around a code block")
    if CommandLine.arguments.contains("--check") {
        // The same document and browsing session must survive a rule update.
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("{}".utf8).write(to: file, options: .atomic)
        try expect((try? SiteRules.load(file)) == nil, "Incomplete rule update rejected")
        let baseline = try await render(.chatGPT, """
            <article data-turn="user"><pre>\(Sample.rounds[0].prompt)</pre></article>
            <article data-turn="assistant"><pre>\(Sample.rounds[0].answer)</pre>
            <button aria-label="Fixture end"></button></article>
            """)
        try expect(baseline.rows.first?.ended == false, "Unknown control does not confirm completion")
        var updated = rules.fields
        updated["completionLabels"]?.append("Fixture end")
        try JSONEncoder().encode(updated).write(to: file, options: .atomic)
        let second = try await Reading.check(view, site: .chatGPT, rules: SiteRules.load(file), fixture: true)
        try expect(second?.rows.first?.ended == true && second?.rows.first?.aOK == true,
                   "New rules applied to existing WebKit page without reload")
    }
    for site in Site.allCases {
        let label = site.rawValue
        let user: String
        let reply: String
        switch site {
        case .chatGPT:
            user = "data-message-author-role='user'"
            reply = "data-message-author-role='assistant'"
        case .claude:
            user = "data-testid='user-message'"
            reply = "data-is-streaming='false'"
        case .deepSeek:
            user = "class='ds-message'"
            reply = "class='ds-message'"
        }
        let outside = "<aside><pre \(user)>\(Sample.rounds[0].prompt)</pre></aside>"
            + "<div contenteditable='true'><pre \(user)>\(Sample.rounds[1].prompt)</pre></div>"
        let ignored = try await render(site, outside + "<pre \(user)>Unrelated</pre>")
        try expect(ignored.rows.isEmpty, "\(label) ignored sidebar, draft and unrelated message")
        let blocked = try await Reading.check(view, site: site, rules: rules)
        try expect(blocked == nil && !site.permits(site.url)
                   && !site.permits(URL(string: "https://\(site.url.host!).invalid/c/123")!),
                   "\(label) origin and login boundary")
        var markup = outside
        for (i, sample) in Sample.rounds.enumerated() {
            markup += "<pre \(user)>\(sample.prompt)</pre>"
            let partial = try await render(site, markup + "<button aria-label='Stop'></button>")
            try expect(partial.pending && partial.rows.last?.aBytes == 0, "\(label) pending \(i + 1)")
            let answer = i == 2 ? "<pre><code>\(sample.answer)</code></pre>" : "<pre>\(sample.answer)</pre>"
            markup += "<article><div \(reply)><div class='ds-markdown markdown standard-markdown'>\(answer)</div></div>"
                + "<button aria-label='Read aloud'></button></article>"
        }
        let completed = try await render(site, markup)
        try expect(completed.rows.map(\.index) == [0, 1, 2]
                   && completed.rows.allSatisfy { $0.qOK && $0.aOK && $0.ended },
                   "\(label) three turns, including code")
        let damaged = markup.replacingOccurrences(of: "    return", with: "return")
            .replacingOccurrences(of: Sample.rounds[1].answer, with: "short")
        let changed = try await render(site, damaged)
        try expect(!changed.rows[1].aOK && !changed.rows[2].qOK && !changed.rows[2].aOK,
                   "\(label) truncated and whitespace changes")
        var observation = SampleObservation()
        let start = ContinuousClock.now
        let first = observation.status(completed, url: view.url, now: start)
        let later = observation.status(completed, url: view.url, now: start + .seconds(1))
        let modified = observation.status(changed, url: view.url, now: start + .seconds(2))
        try expect(!first.contains("通过") && later.components(separatedBy: "通过").count == 4
                   && modified.components(separatedBy: "通过").count == 2, "\(label) independent settling")
        let repeated = try await render(site, markup + markup)
        try expect(observation.status(repeated, url: view.url).contains("重复"),
                   "\(label) ambiguous replays")
    }
}
