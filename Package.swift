// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Parrot",
    platforms: [.macOS(.v14)],
    targets: [
        // C headers of the TinyASR engine; build.sh compiles the Rust library first.
        .target(name: "CTinyASR", linkerSettings: [
            .linkedLibrary("z"),
            .unsafeFlags(["-Lvendor/tinyasr/target/release", "-ltinyasr"]),
        ]),
        .target(name: "ParrotCore", dependencies: ["CTinyASR"]),
        .executableTarget(name: "Parrot", dependencies: ["ParrotCore"]),
        .testTarget(name: "ParrotCoreTests", dependencies: ["ParrotCore"]),
    ]
)
