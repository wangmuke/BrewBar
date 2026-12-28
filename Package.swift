// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BrewBar",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .executableTarget(
            name: "BrewBar"
        )
        // 测试目标需要完整 Xcode 工具链(含 XCTest);当前仅安装 CommandLineTools,
        // 测试文件保留在 Tests/ 下,安装 Xcode 后可重新启用。
    ]
)
