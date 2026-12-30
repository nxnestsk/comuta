// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Comuta",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Comuta", path: "Sources")]
)
