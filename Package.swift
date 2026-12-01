// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RecentFiles",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "RecentFiles", path: "Sources/RecentFiles")
    ]
)
