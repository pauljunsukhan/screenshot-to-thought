// swift-tools-version: 5.10

import PackageDescription

let package = Package(
  name: "screenshot-to-thought",
  platforms: [
    .macOS(.v14)
  ],
  products: [
    .executable(name: "ScreenshotToThought", targets: ["ScreenshotToThought"]),
    .executable(name: "ScreenshotThoughtWorker", targets: ["ScreenshotThoughtWorker"])
  ],
  targets: [
    .target(name: "ScreenshotToThoughtCore"),
    .executableTarget(
      name: "ScreenshotToThought",
      dependencies: ["ScreenshotToThoughtCore"]
    ),
    .executableTarget(
      name: "ScreenshotThoughtWorker",
      dependencies: ["ScreenshotToThoughtCore"]
    ),
    .testTarget(
      name: "ScreenshotToThoughtCoreTests",
      dependencies: ["ScreenshotToThoughtCore"]
    )
  ]
)
