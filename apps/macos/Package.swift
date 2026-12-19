// swift-tools-version: 6.0
// Runs the note logic's tests with `swift test` where Xcode is not installed
// (see test-logic.sh). The app itself is built by build-app.sh or Xcode
// (project.yml); both use the same sources.
import PackageDescription

let package = Package(
    name: "CommonplaceLogic",
    platforms: [.macOS(.v14)],
    targets: [
        .systemLibrary(name: "CommonplaceCoreFFI", path: "build/generated/include"),
        // The generated bindings are not written for the Swift 6 language mode.
        .target(
            name: "CommonplaceCore",
            dependencies: ["CommonplaceCoreFFI"],
            path: "build/generated",
            exclude: ["include"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [.unsafeFlags(["-L", "build/core", "-lcommonplace_ffi"])]),
        .target(name: "CommonplaceNotes", dependencies: ["CommonplaceCore"], path: "Sources/Notes"),
        .testTarget(name: "CommonplaceNotesTests", dependencies: ["CommonplaceNotes"], path: "Tests"),
    ])
