// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ComposeKernelClaimKit",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9)
    ],
    products: [
        .library(name: "ComposeKernelClaimKit", targets: ["ComposeKernelClaimKit"]),
        .executable(name: "ComposeKernelClaimDemo", targets: ["ComposeKernelClaimDemo"])
    ],
    targets: [
        .target(name: "ComposeKernelClaimKit"),
        .executableTarget(name: "ComposeKernelClaimDemo", dependencies: ["ComposeKernelClaimKit"]),
        .testTarget(name: "ComposeKernelClaimKitTests", dependencies: ["ComposeKernelClaimKit"],
                    resources: [.copy("Blind"), .copy("Oracle")])
    ],
    swiftLanguageModes: [.v6]
)
