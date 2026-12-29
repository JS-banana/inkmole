import WebKit

@main
struct Checks {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task {
            do {
                if let index = CommandLine.arguments.firstIndex(of: "--check-residence") {
                    guard CommandLine.arguments.indices.contains(index + 1), let seconds = Int(CommandLine.arguments[index + 1]),
                          (5...3600).contains(seconds) else { exit(2) }
                    try await checkResidence(seconds: seconds)
                    exit(0)
                }
                if CommandLine.arguments.contains("--measure-thread") {
                    try measureLongThreads()
                    exit(0)
                }
                if CommandLine.arguments.contains("--measure-history") {
                    try await measureHistory()
                    exit(0)
                }
                try checkBrand()
                if CommandLine.arguments.contains("--check-brand") { exit(0) }
                let rules = try SiteRules.load(Bundle.main.url(forResource: "Rules", withExtension: "json")!)
                try await checkWorkspace()
                try await checkBookshopJourney()
                try await checkSearchStudy()
                try await checkLookup()
                try await checkWebsitePair()
                try checkRecap()
                try checkRecapIsolation()
                try checkReversibleRecords()
                try await checkTrashDuringCapture()
                try checkClearedSample()
                try checkExportMatrix()
                try checkExportInvalidation()
                try checkMarkedInput()
                try await checkHistoryFeed()
                try checkSnapshotOffsets()
                try await checkRecording()
                try await checkRecordingFault()
                try await checkIdleObservation()
                try await checkIdleRenewal(rules)
                try checkRecordingOwners()
                try checkReadingNavigation()
                try checkComparisonPairs()
                try checkMissingLibrary()
                try checkLibraryProtection()
                try checkAccountHistory()
                try checkScopedCopy()
                try await checkAccountSearch()
                try await checkSpaceChange()
                try await checkProfileComparison()
                try await checkAccountEvents()
                try await checkAccountPages(rules)
                try checkUnlinkedHistory()
                try checkStaleLocalActions()
                try await checkRevokedBranch()
                try await checkStoppedObserver(rules)
                if CommandLine.arguments.contains("--check-isolation") { exit(0) }
                try checkRecordStore()
                try checkRecordPages()
                try checkMalformedHistory()
                try checkHistory()
                try await checkSearchScheduling()
                try await checkOrderedParallelSearch()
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
