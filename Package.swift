// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "TypeVoice",
    platforms: [.macOS("26.0")],
    targets: [.executableTarget(name: "TypeVoice", swiftSettings: [.swiftLanguageMode(.v5)])]
)
