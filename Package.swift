// swift-tools-version:5.9
import PackageDescription

// The manifest is compiled on the host. Linux builds the testable core only.
// macOS also builds the menu-bar executable.
#if os(macOS)
let package = Package(
    name: "Sirchr",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "SirchrCore", targets: ["SirchrCore"]),
        .executable(name: "sirchr", targets: ["sirchr"])
    ],
    targets: [
        .target(name: "SirchrCore", path: "Sources/SirchrCore"),
        .executableTarget(
            name: "sirchr",
            dependencies: ["SirchrCore"],
            path: "App",
            exclude: ["Info.plist", "MenuBarIcon.png", "MenuBarIcon18.png"]
        ),
        .testTarget(
            name: "SirchrCoreTests",
            dependencies: ["SirchrCore"],
            path: "Tests/SirchrCoreTests"
        )
    ]
)
#else
let package = Package(
    name: "Sirchr",
    products: [
        .library(name: "SirchrCore", targets: ["SirchrCore"])
    ],
    targets: [
        .target(name: "SirchrCore", path: "Sources/SirchrCore"),
        .testTarget(
            name: "SirchrCoreTests",
            dependencies: ["SirchrCore"],
            path: "Tests/SirchrCoreTests"
        )
    ]
)
#endif
