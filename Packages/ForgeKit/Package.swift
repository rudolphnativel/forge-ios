// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ForgeKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "GeometryKit", targets: ["GeometryKit"]),
        .library(name: "ScanKit", targets: ["ScanKit"]),
        .library(name: "AIKit", targets: ["AIKit"]),
        .library(name: "DesignSystem", targets: ["DesignSystem"]),
    ],
    targets: [
        // Géométrie pure, sans dépendance Apple : testable sur Mac et Linux.
        .target(name: "GeometryKit"),
        .target(name: "ScanKit", dependencies: ["GeometryKit"]),
        .target(name: "AIKit", dependencies: ["GeometryKit"]),
        .target(name: "DesignSystem"),
        .testTarget(name: "GeometryKitTests", dependencies: ["GeometryKit"]),
        .testTarget(name: "AIKitTests", dependencies: ["AIKit", "GeometryKit"]),
        .testTarget(name: "ScanKitTests", dependencies: ["ScanKit", "GeometryKit"]),
    ]
)
