import AppKit

/// Visible names come from localized resources, never from a storage or process identifier.
enum Brand {
    static let product = text("product")
    static let displayName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? product
    static let icon = Bundle.main.url(forResource: "Inkmole", withExtension: "icns").flatMap(NSImage.init(contentsOf:))

    /// Resolve only the approved local files. Website and history strings never become paths.
    static let marks: [Site: NSImage] = {
        var images: [Site: NSImage] = [:]
        for site in Site.allCases {
            let file = switch site {
            case .chatGPT: ("chatgpt", "svg")
            case .claude: ("claude", "png")
            case .deepSeek: ("deepseek", "png")
            }
            guard let url = Bundle.main.url(forResource: file.0, withExtension: file.1),
                  let image = NSImage(contentsOf: url), image.isValid else { continue }
            image.isTemplate = site == .chatGPT
            images[site] = image
        }
        return images
    }()

    static func text(_ key: String) -> String {
        Bundle.main.localizedString(forKey: key, value: nil, table: "Brand")
    }

    static func command(_ key: String) -> String {
        String(format: text(key), displayName)
    }

    static func title(_ mode: Workbench.Mode) -> String {
        switch mode {
        case .normal: displayName
        case .offline: displayName + " · " + text("offline")
        case .preview: displayName + " · " + text("sample")
        }
    }
}
