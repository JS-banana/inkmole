import AppKit
import WebKit

// A single detached view, one local HTML load and one synthetic draft.
// Page content width here is the whole main column before margins and max-width.
@main
struct ViewportStudy {
    static func main() {
        let application = NSApplication.shared
        if application.activationPolicy() != .prohibited { _ = application.setActivationPolicy(.prohibited) }
        guard application.activationPolicy() == .prohibited else { print("Activation disallowed", application.activationPolicy().rawValue); exit(2) }
        Task {
            do {
                try await measure()
                exit(0)
            } catch {
                print("FAILED", error)
                exit(1)
            }
        }
        application.run()
    }

    static func measure() async throws {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 1190, height: 732), configuration: config)
        page.loadHTMLString("""
            <!doctype html><html lang="zh"><head><meta charset="UTF-8">
            <meta http-equiv="Content-Security-Policy"
              content="default-src 'none'; style-src 'unsafe-inline'; form-action 'none'; base-uri 'none'">
            <style>
            html,body {margin:0; width:100%; height:100%; overflow:hidden}
            body {display:grid; grid-template-columns:232px minmax(0,1fr)}
            textarea {display:block; box-sizing:border-box; width:100%; height:74px}
            </style></head><body><aside>站点侧栏</aside>
            <main><textarea autocomplete="off" spellcheck="false"></textarea></main></body></html>
            """, baseURL: nil)
        let timeout = ContinuousClock.now + .seconds(8)
        while page.isLoading && .now < timeout { try await Task.sleep(for: .milliseconds(20)) }
        guard !page.isLoading, page.url?.absoluteString == "about:blank", page.window == nil else {
            throw NSError(domain: "Expected isolated about:blank", code: 1)
        }
        let seed = "再短一点，把周六留下。"
        _ = try await page.callAsyncJavaScript("""
            window.fixtureDraft = document.querySelector("textarea");
            window.fixtureDraft.value = text;
            window.fixtureDraft.setSelectionRange(2, 2);
            return true;
            """, arguments: ["text":seed], in:nil, contentWorld:.page)
        print("step,hostWidthPt,hostHeightPt,toolbarPt,appRailPt,lookupPt,viewportWidthPx,viewportHeightPx,siteRailPx,mainColumnPx,sameTextarea,draftPreserved,selectionPreserved")
        let scenarios: [(Int,Int,Int,Int)] = [
            (1190,780,0,0),(1190,780,60,0),(1190,780,0,320),(1190,780,60,320),
            (800,550,0,0),(800,550,60,0),(800,550,0,320),(800,550,60,320),
            (800,550,0,0),(1190,780,0,0)
        ]
        for (index, c) in scenarios.enumerated() {
            let (w,h,rail,find) = c
            let width = w - rail - find
            let height = h - 48
            page.frame = NSRect(x: rail + find, y: 0, width: width, height: height)
            let until = ContinuousClock.now + .seconds(3)
            var samples = [Int]()
            repeat {
                try await Task.sleep(for: .milliseconds(30))
                let values = try await page.callAsyncJavaScript("""
                    const draft = document.querySelector('textarea');
                    const width = (s) => document.querySelector(s).getBoundingClientRect().width;
                    return [innerWidth, innerHeight, width("aside"), width("main"),
                      +(draft === window.fixtureDraft), +(draft.value === text),
                      +(draft.selectionStart === 2 && draft.selectionEnd === 2)];
                    """, arguments:["text":seed], in:nil, contentWorld:.page)
                if let results = values as? [Int], results.count == 7 {
                    samples = results
                    if results[0] == width && results[1] == height { break }
                }
            } while .now < until
            guard samples.count == 7, page.window == nil, page.url?.absoluteString == "about:blank" else {
                throw NSError(domain:"Invalid DOM result",code:2)
            }
            print(([index + 1,w,h,48,rail,find] + samples).map(String.init).joined(separator:","))
            guard samples[0] == width && samples[1] == height else {
                throw NSError(domain:"Viewport did not converge",code:3)
            }
        }
    }
}
