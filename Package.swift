// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PhotoView",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "PhotoView", targets: ["PhotoView"]),
        .library(name: "PhotoViewCore", targets: ["PhotoViewCore"]),
    ],
    targets: [
        // Folder reading, decoding, editing and saving. Contains no UI.
        .target(name: "PhotoViewCore"),
        // The app: windows, stores and screens.
        .executableTarget(name: "PhotoView", dependencies: ["PhotoViewCore"]),
        .testTarget(name: "PhotoViewCoreTests", dependencies: ["PhotoViewCore"]),
        // Opens real windows and sends them keys and mouse events.
        .testTarget(name: "PhotoViewTests", dependencies: ["PhotoView", "PhotoViewCore"]),
    ],
    swiftLanguageModes: [.v6]
)
