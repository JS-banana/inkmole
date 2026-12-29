import WebKit

enum WorkspaceFailure: Error { case timeout, missingTab }

func awaitSample(_ condition: () async throws -> Bool, seconds: Int = 6) async throws {
    let deadline = ContinuousClock.now + .seconds(seconds)
    while try await !condition() {
        guard .now < deadline else { throw WorkspaceFailure.timeout }
        try await Task.sleep(for: .milliseconds(30))
    }
}

func opened(_ site: Site, in model: Workbench) async throws -> BrowserTab {
    model.visit(site)
    guard let tab = model.browsers[site], tab.sample != nil else { throw WorkspaceFailure.missingTab }
    try await awaitSample {
        guard tab.sample?.allows(tab.view, fixture: tab.sample?.context.conversation.remote) == true else { return false }
        return try await tab.view.evaluateJavaScript("document.readyState === 'complete' && !!document.querySelector('[data-composer]')") as? Bool == true
    }
    return tab
}

func checkWorkspace() async throws {
    let parent = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: parent) }
    let location = parent.appending(path: "Missing/Library/Records.sqlite")
    let ordinary = Workbench(mode: .normal, location: { location })
    try require(ordinary.page == .start && ordinary.browsers.isEmpty && ordinary.missingLibrary,
                "Chat-first start does not open a site or silently create a library")
    ordinary.library()
    try require(ordinary.page == .history && ordinary.missingLibrary && !FileManager.default.fileExists(atPath: location.path),
                "An absent library retains the explicit local recovery path")
    ordinary.close()

    for mode in [Workbench.Mode.offline, .preview] {
        let model = Workbench(mode: mode, location: { location })
        for site in Site.allCases { model.visit(site); model.show(site) }
        try require(model.page == .history && !model.hasWebsites && model.browsers.isEmpty,
                    "Offline and plain sample entries cannot create website views")
        model.close()
    }
    let model = try Bookshop.make()
    defer { model.close() }
    model.show(.claude)
    try require(model.browsers.isEmpty && model.currentSite == nil && model.hasWebsites,
                "An explicit sample factory cannot bypass the live-site guard")
    let a = try await opened(.chatGPT, in: model)
    let original = a.view
    let id = a.sample?.context.viewID
    try require(model.browsers.count == 1 && !original.configuration.websiteDataStore.isPersistent &&
                original.url?.absoluteString == "about:blank" && model.page == .web,
                "Only the chosen site has a nonpersistent page")
    _ = try await original.evaluateJavaScript("""
        window.original = document.querySelector('[data-composer]');
        original.value = '再短一点，周六';
        original.setSelectionRange(2,5);
        document.querySelector('#nav-toggle').click(); true
        """)
    model.library()
    let row = model.history.rows[0]
    model.select(row.reference)
    let c = try await opened(.claude, in: model)
    try require(c.view !== original && c.view.configuration.websiteDataStore !== original.configuration.websiteDataStore &&
                model.currentSite == .claude && model.selected == row.reference,
                "Website choice is independent of the local selection and other page storage")
    let other = try await c.view.evaluateJavaScript("!document.body.classList.contains('closed') && !document.body.innerText.includes('再短一点，周六')")
    try require(other as? Bool == true, "Collapsing one site's navigation does not alter its neighbor or copy the draft")
    let again = try await opened(.chatGPT, in: model)
    let intact = try await original.evaluateJavaScript("""
        original === document.querySelector('[data-composer]') && original.value === '再短一点，周六' &&
        original.selectionStart === 2 && original.selectionEnd === 5 && document.body.classList.contains('closed')
        """)
    try require(again === a && again.sample?.context.viewID == id && intact as? Bool == true &&
                model.browsers.count == 2 && !model.history.rows.contains(where: { $0.prompt == "再短一点，周六" }),
                "Single-site round trip keeps one document, navigation, draft and selection without retaining a draft")
    model.close()
    model.visit(.deepSeek)
    try require(model.browsers.isEmpty && model.history.rows.isEmpty && !a.isAvailable,
                "Closing releases the sample pages and rejects later interaction")
}
