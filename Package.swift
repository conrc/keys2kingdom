// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Keys2Kingdom",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "k2k", targets: ["Keys2Kingdom"])
    ],
    targets: [
        .executableTarget(name: "Keys2Kingdom")
    ]
)
