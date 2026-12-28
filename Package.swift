// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TesseraeDesk",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(name: "TesseraeCore", targets: ["TesseraeCore"]),
        .executable(name: "TesseraeDesk", targets: ["TesseraeDesk"])
    ],
    dependencies: [
        // Automatic updates (see ../GEMINI.md).
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0")
    ],
    targets: [
        .target(
            name: "TesseraeCore",
            path: "Sources/TesseraeCore"
        ),
        .executableTarget(
            name: "TesseraeDesk",
            dependencies: ["TesseraeCore", .product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/TesseraeDesk"
        ),
        .testTarget(
            name: "TesseraeCoreTests",
            dependencies: ["TesseraeCore"],
            path: "Tests/TesseraeCoreTests"
        )
    ]
)
