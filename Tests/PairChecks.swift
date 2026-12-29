import WebKit

func checkWebsitePair() async throws {
    let model = try Bookshop.make(empty: true)
    defer { model.close() }
    let left = try await opened(.chatGPT, in: model)
    try require(!model.canTogglePair(width: 800) && model.canTogglePair(width: 1190),
                "U03 the toolbar and menu only offer a new pair when both inputs can fit")
    model.beginPair(with: .chatGPT)
    try require(model.pair == nil && model.browsers.count == 1, "A site cannot be mounted on both sides")
    model.beginPair(with: .claude)
    guard let right = model.browsers[.claude], let pair = model.pair else { throw WorkspaceFailure.missingTab }
    try await awaitSample { right.sample?.allows(right.view, fixture: "weekend") == true }
    let leftRule = model.recording[.chatGPT], rightRule = model.recording[.claude]
    leftRule.confirm(.full, editing: leftRule.edit)
    rightRule.confirm(.full, editing: rightRule.edit)
    try await awaitSample {
        let a = try await hasListener(left)
        let b = try await hasListener(right)
        return a && b
    }
    try require(pair.sites == [.chatGPT, .claude] && model.currentTab === left &&
                model.displayedSites(width: 1190) == pair.sites && model.displayedSites(width: 800) == [.chatGPT],
                "U03 shrinking a pair leaves one mounted site without changing column order")

    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1190, height: 690),
                          styleMask: [.borderless], backing: .buffered, defer: false)
    let host = WebsiteView.WebContainer(frame: NSRect(x: 0, y: 0, width: 1190, height: 690))
    window.contentView = host
    defer { window.contentView = nil }
    host.display(model.browsers, visible: pair.sites, restoring: false)
    host.layoutSubtreeIfNeeded()
    try require(left.view.superview === host && right.view.superview === host && host.subviews.count == 2 &&
                left.view.frame.maxX + 1 == right.view.frame.minX && right.view.frame.maxX == 1190,
                "U03 two native WebKit frames are adjacent, unique and non-overlapping")
    try await checkPairPopups(left: left, right: right)
    let original = left.view
    _ = try await left.view.evaluateJavaScript("""
        window.savedEditor = document.querySelector('[data-composer]');
        savedEditor.value = '甲的半句草稿';
        savedEditor.setSelectionRange(1, 4);
        true
        """)
    _ = try await right.view.evaluateJavaScript("""
        window.savedEditor = document.querySelector('[data-composer]');
        savedEditor.textContent = '丙的半句草稿';
        true
        """)
    model.interact(with: right)
    model.search()
    model.query = "我的本机关键词"
    host.display(model.browsers, visible: model.displayedSites(width: 1190), restoring: false)
    try require(model.currentTab === right && model.lookupOrigin == .claude && left.view.isHidden && !right.view.isHidden &&
                model.displayedSites(width: 800).isEmpty, "U03 lookup retains the last column and covers both on narrow windows")
    model.escapeLookup(composing: false)
    host.display(model.browsers, visible: model.displayedSites(width: 1190), restoring: true)
    let a = try await left.view.evaluateJavaScript("""
        savedEditor.value === '甲的半句草稿' && savedEditor.selectionStart === 1 && savedEditor.selectionEnd === 4 &&
        !document.body.innerText.includes('丙的半句草稿') && !document.body.innerText.includes('我的本机关键词')
        """)
    let b = try await right.view.evaluateJavaScript("""
        savedEditor.innerText === '丙的半句草稿' && !document.body.innerText.includes('甲的半句草稿') &&
        !document.body.innerText.includes('我的本机关键词')
        """)
    try require(a as? Bool == true && b as? Bool == true && model.currentTab === right &&
                model.pair == pair && model.history.rows.isEmpty && !left.view.isHidden && !right.view.isHidden,
                "U03 two drafts and a search term cannot cross a page or enter local records")
    try await sampleSubmit("再试一次", to: left)
    model.interact(with: left)
    try await sampleSubmit("再试一次", to: right)
    model.interact(with: right)
    try await awaitSample { model.history.rows.filter { $0.state == "partial" }.count == 2 }
    let rightFragment = model.history.rows.first { $0.site == "Claude" }
    rightRule.pause()
    try await awaitSample { model.history.rows.contains { $0.site == "ChatGPT" && $0.state == "complete" } }
    let finished = model.history.rows.first { $0.site == "ChatGPT" }
    try require(model.currentTab === right && model.history.rows.count == 2 && finished?.reference != rightFragment?.reference &&
                finished?.prompt == rightFragment?.prompt && finished?.answer == "周六，来海边翻一页。" &&
                model.history.rows.first(where: { $0.site == "Claude" }) == rightFragment && left.scope == .full,
                "I06 concurrent identical submissions stay separate, pausing the foreground column preserves only its fragment")
    let report = await left.compare()
    try require(report?.contains("本地 1 轮") == true && model.currentTab === right,
                "I06 checking one column cannot use or focus the other site")
    model.endPair()
    try require(model.currentTab === right && model.pair == nil && !left.view.isLoading && model.browsers.count == 2,
                "U03 ending a pair keeps the last interaction and both instances")
    model.beginPair(with: .chatGPT)
    model.visit(.chatGPT)
    try require(model.pair?.sites == [.claude, .chatGPT] && model.currentTab === left && left.view === original,
                "Reopening in reverse order never reloads or swaps document identities")
    left.webViewWebContentProcessDidTerminate(right.view)
    let old = right.sample!.context
    right.sample!.library.detach(.claude, viewID: old.viewID)
    let stale = await right.compare()
    try require(stale == nil && rightRule.block == .identity && leftRule.effective == .full &&
                model.currentTab === left && left.issue == nil && model.history.rows.count == 2,
                "I06 an interrupted or stale peer cannot present a report or interrupt the other column")
    model.visit(.deepSeek)
    try require(model.pair == nil && model.currentSite == .deepSeek && model.browsers.count == 3,
                "Selecting a third service returns to a single site, retaining the first two")
    model.interact(with: right)
    try require(model.currentSite == .deepSeek, "A hidden tab cannot steal the interaction target")
}

/// The fixture uses the same WKUIDelegate as the application. Only two isolated
/// about:blank documents can invoke it here; neither child window is ordered front.
private func checkPairPopups(left: BrowserTab, right: BrowserTab) async throws {
    guard left.isSample, right.isSample, left.isAvailable, right.isAvailable else { throw WorkspaceFailure.missingTab }
    for tab in [left, right] {
        tab.view.uiDelegate = tab
        _ = try await tab.view.evaluateJavaScript("window.testPopup = window.open('about:blank', '_blank'); true")
    }
    try await awaitSample { left.popupViews.count == 1 && right.popupViews.count == 1 }
    guard let a = left.popupViews.first, let b = right.popupViews.first else { throw WorkspaceFailure.missingTab }
    try require(a !== b && a.configuration.websiteDataStore === left.view.configuration.websiteDataStore &&
                b.configuration.websiteDataStore === right.view.configuration.websiteDataStore &&
                a.configuration.websiteDataStore !== b.configuration.websiteDataStore &&
                a.uiDelegate === left && b.uiDelegate === right,
                "I06 actual WebKit popups retain only their own opener configuration and delegate")
    left.webViewDidClose(b)
    try require(right.popupViews.count == 1 && left.popupViews.count == 1,
                "I06 a foreign child callback cannot close either site's popup")
    _ = try await left.view.evaluateJavaScript("window.testPopup.close(); true")
    try await awaitSample { left.popupViews.isEmpty }
    try require(right.popupViews.first === b && left.scope == .full && right.scope == .full,
                "I06 popup closure does not interrupt the sibling window or either observer")
    right.closePopups()
    left.view.uiDelegate = nil
    right.view.uiDelegate = nil
}
