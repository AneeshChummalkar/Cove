// swift-tools-version: 5.9

import PackageDescription

let package = Package(
  name: "CoveNotchOverlay",
  platforms: [
    .macOS(.v13)
  ],
  targets: [
    .executableTarget(
      name: "CoveNotchOverlay"
    ),
    .testTarget(
      name: "CoveNotchOverlayTests",
      dependencies: ["CoveNotchOverlay"]
    )
  ]
)
