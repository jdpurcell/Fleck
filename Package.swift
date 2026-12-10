// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Fleck",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", from: "1.99.6")
    ],
    targets: [
        .executableTarget(
            name: "Fleck",
            dependencies: [.product(name: "SwiftTerm", package: "SwiftTerm")],
            path: "Sources/Fleck",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FleckTests",
            dependencies: ["Fleck"],
            path: "Tests/FleckTests"
        ),
    ]
)
