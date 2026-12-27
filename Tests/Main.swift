import WebKit

@main
struct Checks {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task {
            do {
                if CommandLine.arguments.contains("--measure-history") {
                    try measureHistory()
                    exit(0)
                }
                let rules = try SiteRules.load(Bundle.main.url(forResource: "Rules", withExtension: "json")!)
                try checkRecordStore()
                try checkHistory()
                try await checkSearchScheduling()
                try await checkComparison()
                try await checkExamples(rules: rules)
                try await checkRetention(rules)
                try await checkNewQuestions(rules: rules)
                exit(0)
            } catch {
                print("FAIL", error)
                exit(1)
            }
        }
        app.run()
    }
}

func require(_ result: Bool, _ label: String) throws {
    guard result else { throw NSError(domain: label, code: 1) }
    print("PASS", label)
}
