// swift-tools-version: 6.1
import PackageDescription

let bridgeMode = (Context.environment["SKIP_BRIDGE"] ?? "0") != "0"
let fuseMode = Context.environment["SKIP_MODE"] == "fuse" || bridgeMode

let package = Package(
    name: "skip-tipkit",
    defaultLocalization: "en",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .watchOS(.v9), .macCatalyst(.v16)],
    products: [
        .library(name: "SkipTipKit", type: .dynamic, targets: ["SkipTipKit"])
    ],
    dependencies: [
        .package(url: "https://github.com/skiptools/skip.git", from: "1.9.26"),
        .package(url: "https://github.com/skiptools/skip-ui.git", from: "1.69.0")
    ],
    targets: [
        .target(
            name: "SkipTipKit",
            dependencies: [.product(name: "SkipUI", package: "skip-ui")],
            plugins: [.plugin(name: "skipstone", package: "skip")]
        ),
        .testTarget(
            name: "SkipTipKitTests",
            dependencies: [
                "SkipTipKit",
                .product(name: "SkipTest", package: "skip")
            ],
            plugins: [.plugin(name: "skipstone", package: "skip")]
        )
    ]
)

if fuseMode {
    package.dependencies += [
        .package(url: "https://github.com/skiptools/skip-fuse.git", from: "1.0.3"),
        .package(url: "https://github.com/skiptools/skip-fuse-ui.git", from: "1.0.0")
    ]
    package.targets.first { $0.name == "SkipTipKit" }?.dependencies += [
        .product(name: "SkipFuse", package: "skip-fuse"),
        .product(name: "SkipFuseUI", package: "skip-fuse-ui")
    ]
}
