// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "FileMateCore",
    platforms: [.macOS(.v14)],
    products: [.library(name: "FileMateCore", targets: ["FileMateCore"])],
    targets: [
        .target(name: "FileMateCore"),
        .testTarget(name: "FileMateCoreTests", dependencies: ["FileMateCore"]),
    ]
)
