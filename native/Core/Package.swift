// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "FamilyRxCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "FamilyRxCore", targets: ["FamilyRxCore"])],
    targets: [
        .target(name: "FamilyRxCore"),
        .testTarget(name: "FamilyRxCoreTests", dependencies: ["FamilyRxCore"])
    ]
)
