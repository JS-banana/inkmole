import AppKit

func checkBrand() throws {
    let bundle = Bundle.main
    try require(bundle.bundleIdentifier == "com.amberkeeper.macos.tests" &&
                bundle.object(forInfoDictionaryKey: "CFBundleIconFile") as? String == "Inkmole.icns" &&
                Brand.icon?.isValid == true && bundle.url(forResource: "logo", withExtension: "png") == nil,
                "Isolated test bundle loads the production icon without the old PNG")
    let localized = bundle.preferredLocalizations.first?.hasPrefix("zh") == true
    if let index = CommandLine.arguments.firstIndex(of: "--check-brand") {
        try require(CommandLine.arguments.last == Brand.product && index + 1 == CommandLine.arguments.count - 1,
                    "Expected language selected for the current process")
    }
    let name = localized ? "小矿灯测试版" : "Inkmole Tests"
    try require(Brand.product == (localized ? "小矿灯" : "Inkmole") && Brand.displayName == name &&
                Brand.title(.normal) == name && Brand.title(.offline) == name + (localized ? " · 离线阅读" : " · Offline") &&
                Brand.title(.preview) == name + (localized ? " · 示例资料库" : " · Sample Library"),
                "Localized product name, channel and three window modes")
    try require(Brand.command("about") == (localized ? "关于" : "About ") + name &&
                Brand.command("hide") == (localized ? "隐藏" : "Hide ") + name &&
                Brand.command("quit") == (localized ? "退出" : "Quit ") + name,
                "App menu uses the localized bundle display name")
    let location = try RecordStore.location
    try require(location.path.hasSuffix("/AmberKeeper Dev/Library/Records.sqlite"),
                "Display name never determines the development database path")
}
