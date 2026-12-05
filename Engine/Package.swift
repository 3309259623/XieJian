// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "XieJianEngine",
    platforms: [
        .iOS(.v16),
        // 引擎只用 Foundation，在 macOS 上也能编：Codemagic 构建机跑
        // `swift test` 时用 macOS SDK，不声明 macOS 会报平台不支持。
        .macOS(.v13),
    ],
    products: [
        .library(name: "XieJianEngine", targets: ["XieJianEngine"]),
    ],
    targets: [
        .target(
            name: "XieJianEngine",
            path: "Sources/XieJianEngine"
        ),
        .testTarget(
            name: "XieJianEngineTests",
            dependencies: ["XieJianEngine"],
            path: "Tests/XieJianEngineTests"
        ),
    ]
)
