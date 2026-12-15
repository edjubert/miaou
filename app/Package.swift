// swift-tools-version: 6.0
import PackageDescription
import Foundation

// The app sources are globbed, so a new file joins the target without an edit
// here. SwiftPM caches the evaluated manifest, so a file added on disk only
// lands once this manifest changes: bump this comment when you add one: weather overlay tests.
let appDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
// Sources may sit in per-season folders under Sources/Miaou, so the list walks
// the tree instead of reading only the top level.
let miaouSources = appDirectory.appendingPathComponent("Sources/Miaou")
let walked: [URL] = (try FileManager.default.enumerator(
    at: miaouSources,
    includingPropertiesForKeys: nil
)?.compactMap { $0 as? URL } ?? []).filter { $0.pathExtension == "swift" }
let root = miaouSources.path + "/"
let appSources: [String] = walked
    .map { url -> String in "Sources/Miaou/" + String(url.path.dropFirst(root.count)) }
    .sorted()

let package = Package(
    name: "Miaou",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Miaou",
            path: ".",
            exclude: ["Sources/MiaouTests", "Widget", "Info.plist", "Miaou.entitlements",
                      "Makefile", "README.md", "Resources", "scripts", "build-app.py", "Miaou.app"],
            sources: appSources + ["Shared"],
            resources: [.process("Sources/Miaou/Resources")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "MiaouTests",
            dependencies: ["Miaou"],
            path: "Sources/MiaouTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
