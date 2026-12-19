// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacDeskKit",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "MacDeskKit", targets: ["MacDeskKit"])],
    dependencies: [.package(path: "MacDeskKitProbe")],
    targets: [
        .executableTarget(
            name: "MacDeskKit",
            dependencies: [
                .product(name: "PowerMessages", package: "MacDeskKitProbe"),
                .product(name: "DockFilterCore", package: "MacDeskKitProbe")
            ]
        ),
        .testTarget(name: "MacDeskKitTests", dependencies: ["MacDeskKit"])
    ]
)
