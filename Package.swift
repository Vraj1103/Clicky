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
        .testTarget(name: "CuefinCoreTests", dependencies: ["CuefinCore"])
    ]
)

#if os(macOS)
package.products.append(.executable(name: "Cuefin", targets: ["Launcher"]))
package.targets.append(.executableTarget(name: "Launcher", dependencies: ["CuefinKit"]))
package.targets.append(.target(name: "CuefinKit", dependencies: ["CuefinCore"], path: "Sources/Cuefin",
                               resources: [.copy("Illustrations")]))
package.targets.append(.testTarget(name: "CuefinMacTests", dependencies: ["CuefinKit"]))
#endif
