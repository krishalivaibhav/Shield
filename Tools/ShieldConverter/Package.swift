// swift-tools-version:5.9
// ShieldCore = filter catalog + download/convert logic (shared by the app and the CLI).
// shield-convert = command-line tool that regenerates the bundled blockerList.json files.
import PackageDescription

let package = Package(
    name: "ShieldConverter",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ShieldCore", targets: ["ShieldCore"]),
        .executable(name: "shield-convert", targets: ["shield-convert"]),
    ],
    dependencies: [
        .package(url: "https://github.com/AdguardTeam/SafariConverterLib", exact: "4.3.1"),
    ],
    targets: [
        .target(
            name: "ShieldCore",
            dependencies: [.product(name: "ContentBlockerConverter", package: "SafariConverterLib")]
        ),
        .executableTarget(name: "shield-convert", dependencies: ["ShieldCore"]),
    ]
)
