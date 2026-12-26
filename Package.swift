// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Fletch",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "CursorSPI", publicHeadersPath: "include"),
        .target(name: "FletchCore", dependencies: ["CursorSPI"]),
        .executableTarget(name: "Fletch", dependencies: ["FletchCore"]),
        .executableTarget(name: "fletch-tool", dependencies: ["FletchCore"]),
    ]
)
