import AppKit

func checkBrand() throws {
    let bundle = Bundle.main
    try require(bundle.bundleIdentifier == "com.amberkeeper.macos.tests" &&
                bundle.object(forInfoDictionaryKey: "CFBundleIconFile") as? String == "Inkmole.icns" &&
                Brand.icon?.isValid == true && bundle.url(forResource: "logo", withExtension: "png") == nil,
                "Isolated test bundle loads the production icon without the old PNG")
    let locale = bundle.preferredLocalizations.first
    if let index = CommandLine.arguments.firstIndex(of: "--check-brand") {
        try require(index + 2 == CommandLine.arguments.count && CommandLine.arguments.last == locale,
                    "The requested localization was actually loaded, independently of the product name")
    }
    let words: [String]
    switch locale {
    case "zh-Hans": words = ["关于 ", "隐藏 ", "退出 ", "离线阅读", "示例资料库", "搜索本机记录"]
    case "zh-Hant": words = ["關於 ", "隱藏 ", "結束 ", "離線閱讀", "範例資料庫", "搜尋本機記錄"]
    default: words = ["About ", "Hide ", "Quit ", "Offline", "Sample Library", "Search Local History"]
    }
    let name = "Inkmole Tests"
    try require(Brand.product == "Inkmole" && Brand.displayName == name &&
                bundle.object(forInfoDictionaryKey: "CFBundleName") as? String == name &&
                Brand.title(.normal) == name && Brand.title(.offline) == name + " · " + words[3] &&
                Brand.title(.preview) == name + " · " + words[4],
                "One product name, a stable channel and localized modes")
    try require(Brand.command("about") == words[0] + name && Brand.command("hide") == words[1] + name &&
                Brand.command("quit") == words[2] + name && Brand.text("search") == words[5],
                "Menu verbs use the expected localization")
    try require(Site.allCases.allSatisfy { Brand.marks[$0]?.isTemplate == ($0 == .chatGPT) },
                "Only the monochrome service mark adapts to foreground color")
    let navigation: [String] = switch locale {
    case "zh-Hans": ["设置…", "并排网页…", "结束并排", "重新载入官网", "本机记录"]
    case "zh-Hant": ["設定…", "並排網頁…", "結束並排", "重新載入網站", "本機記錄"]
    default: ["Settings…", "Show Two Websites…", "End Side by Side", "Reload Website", "Local History"]
    }
    try require(["settings","pair","endPair","reload","history"].map(Brand.text) == navigation,
                "Settings and website commands independently match the chosen language")
    let location = try RecordStore.location
    try require(location.path.hasSuffix("/AmberKeeper Dev/Library/Records.sqlite") &&
                Site.allCases.map { $0.profileID.uuidString } == [
                    "96F6B454-D38F-4360-B2F9-34001D27FF24", "341DD31E-937D-415E-A0C4-80BE5ADC6E9F",
                    "FF94453B-4C99-4E0C-B5E1-3C988D48FCA8"],
                "Display name never changes the database or website identities")
    for (file, ext) in [("chatgpt", "svg"), ("claude", "png"), ("deepseek", "png")] {
        let image = bundle.url(forResource: file, withExtension: ext).flatMap(NSImage.init(contentsOf:))
        try require(image?.isValid == true && image?.tiffRepresentation != nil, "Local mark loads: " + file)
    }
}
