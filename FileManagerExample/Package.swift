// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "FileManagerExample",
    platforms: [
        .macOS(.v10_15)
    ],
    products: [
        .executable(
            name: "FileManagerExample",
            targets: ["FileManagerExample"])
    ],
    dependencies: [
        .package(name: "FileSystemNodePackage", path: "../FileSystemNodePackage")
    ],
    targets: [
        .executableTarget(
            name: "FileManagerExample",
            dependencies: [
                .product(name: "FileSystemNode", package: "FileSystemNodePackage")
            ])
    ]
)