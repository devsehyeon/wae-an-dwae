// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Spellcheck",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.9.0"),
    ],
    targets: [
        .executableTarget(
            name: "Spellcheck",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/Spellcheck",
            swiftSettings: [.swiftLanguageMode(.v5)],
            // Sparkle.framework sits in the app's Contents/Frameworks (scripts/build-app.sh puts
            // it there), and next to the executable in .build for `swift run` and tests.
            linkerSettings: [.unsafeFlags([
                "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks",
                "-Xlinker", "-rpath", "-Xlinker", "@loader_path",
            ])]
        ),
        .testTarget(
            name: "SpellcheckTests",
            dependencies: ["Spellcheck"],
            path: "Tests/SpellcheckTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
