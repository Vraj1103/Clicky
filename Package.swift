// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Cuefin",
    platforms: [.macOS("14.2")],
    products: [
        .library(name: "CuefinCore", targets: ["CuefinCore"]),
        .executable(name: "cuefin-probe", targets: ["Probe"])
    ],
    targets: [
        .target(name: "CuefinCore"),
        .executableTarget(name: "Probe", dependencies: ["CuefinCore"]),
        .testTarget(name: "CuefinCoreTests", dependencies: ["CuefinCoreTestsSupport", "CuefinCore"]),
        .target(name: "CuefinCoreTestsSupport", dependencies: ["CuefinCore"], path: "Tests/Support")
    ]
)

#if os(macOS)
package.products.append(.executable(name: "Cuefin", targets: ["Cuefin"]))
package.targets.append(.executableTarget(name: "Cuefin", dependencies: ["CuefinCore"]))
package.targets.append(.testTarget(name: "CuefinMacTests", dependencies: ["Cuefin"]))
#endif
