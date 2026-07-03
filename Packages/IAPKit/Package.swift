// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "IAPKit",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v15),
        .macOS(.v12),
    ],
    products: [
        .library(name: "IAPKit", targets: ["IAPKit"]),
        // 供宿主 App 的测试 target 复用 mock 与 fixtures
        .library(name: "IAPKitTesting", targets: ["IAPKitTesting"]),
    ],
    targets: [
        .target(
            name: "IAPKit",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "IAPKitTesting",
            dependencies: ["IAPKit"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // 纯单元测试：不依赖 StoreKit 运行时，swift test 可直接跑
        .testTarget(
            name: "IAPKitTests",
            dependencies: ["IAPKit", "IAPKitTesting"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // 集成测试：SKTestSession + .storekit，需 Xcode / xcodebuild + 模拟器运行
        .testTarget(
            name: "IAPKitIntegrationTests",
            dependencies: ["IAPKit"],
            resources: [.copy("Resources/IAPKitTest.storekit")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
