// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Twig",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Twig", targets: ["Twig"]),
        .executable(name: "TwigInspect", targets: ["TwigInspect"]),
        .library(name: "TwigCore", targets: ["TwigCore"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.0")
    ],
    targets: [
        .target(name: "TwigCore"),
        .target(name: "TwigSync"),
        .executableTarget(
            name: "Twig",
            dependencies: ["TwigCore", "TwigSync", .product(name: "Sparkle", package: "Sparkle")],
            // script/bundle.sh copies Sparkle.framework into Contents/Frameworks.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .executableTarget(name: "TwigInspect", dependencies: ["TwigCore"]),
        .testTarget(name: "TwigCoreTests", dependencies: ["TwigCore"]),
        .testTarget(name: "TwigSyncTests", dependencies: ["TwigSync"])
    ]
)
