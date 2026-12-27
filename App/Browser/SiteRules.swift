import Foundation

struct SiteRules {
    let fields: [String: [String]]

    static func load(_ file: URL) throws -> SiteRules {
        guard file.isFileURL, file.pathExtension == "json" else {
            throw NSError(domain: "Expected a local rules file", code: 1)
        }
        let data = try Data(contentsOf: file)
        let fields = try JSONDecoder().decode([String: [String]].self, from: data)
        let required: Set<String> = ["chatGPTInputClasses", "chatGPTAnswerClasses", "claudeAnswerClasses",
                                     "deepSeekAnswerClasses", "completionLabels", "deepSeekCompletionLabels"]
        guard Set(fields.keys) == required, fields.values.allSatisfy({ (1...16).contains($0.count) }),
              fields.values.joined().allSatisfy({ (1...80).contains($0.utf8.count)
                  && !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  && $0.rangeOfCharacter(from: .controlCharacters) == nil }) else {
            throw NSError(domain: "Invalid site rules", code: 1)
        }
        return SiteRules(fields: fields)
    }
}

func pageScript(_ name: String) throws -> String {
    try ["Messages", name].map {
        guard let url = Bundle.main.url(forResource: $0, withExtension: "js") else {
            throw NSError(domain: "Missing browser resource", code: 1)
        }
        return try String(contentsOf: url, encoding: .utf8)
    }.joined(separator: "\n")
}
