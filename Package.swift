// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "XenericNotch",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "XenericNotch",
            targets: ["XenericNotch"]
        )
    ],
    targets: [
        .executableTarget(
            name: "XenericNotch",
            path: "Sources/XenericNotch",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
