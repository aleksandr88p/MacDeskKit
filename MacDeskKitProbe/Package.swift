// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacDeskKitProbe",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "lid-probe", targets: ["LidProbe"]),
        .executable(name: "dock-probe", targets: ["DockProbe"]),
        .executable(name: "bt-probe", targets: ["BluetoothProbe"]),
        .library(name: "PowerMessages", targets: ["PowerMessages"]),
        .library(name: "DockFilterCore", targets: ["DockFilterCore"])
    ],
    targets: [
        .target(name: "PowerMessages"),
        .executableTarget(name: "LidProbe", dependencies: ["PowerMessages"]),
        .target(name: "DockFilterCore"),
        .executableTarget(name: "DockProbe", dependencies: ["PowerMessages", "DockFilterCore"]),
        .executableTarget(name: "BluetoothProbe"),
        .testTarget(name: "DockProbeTests", dependencies: ["DockFilterCore"])
    ]
)
