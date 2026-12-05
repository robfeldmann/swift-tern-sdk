// swift-tools-version: 6.3

import PackageDescription

/// What every target builds with: no unsafe constructs, no warnings, and the language's
/// upcoming defaults.
let settings: [SwiftSetting] = [
  .strictMemorySafety(),
  .treatAllWarnings(as: .error),
  .enableUpcomingFeature("ExistentialAny"),
  .enableUpcomingFeature("InferIsolatedConformances"),
  .enableUpcomingFeature("InternalImportsByDefault"),
  .enableUpcomingFeature("MemberImportVisibility"),
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
]

let package = Package(
  name: "swift-tern-sdk",
  platforms: [
    .iOS(.v26),
    .macOS(.v26),
  ],
  products: [
    .library(name: "TernCore", targets: ["TernCore"]),
    .library(name: "TernSDK", targets: ["TernSDK"]),
    .library(name: "TernWire", targets: ["TernWire"]),
  ],
  dependencies: [
    .package(url: "https://github.com/pointfreeco/swift-custom-dump", from: "1.3.3")
  ],
  targets: [
    .executableTarget(
      name: "core-example",
      dependencies: ["TernCore", "TernWire"],
      path: "Examples/core-example",
      swiftSettings: settings
    ),
    .target(name: "TernCore", dependencies: ["TernWire"], swiftSettings: settings),
    .testTarget(
      name: "TernCoreTests",
      dependencies: [
        "TernCore",
        "TernWire",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ],
      swiftSettings: settings
    ),
    .target(
      name: "TernSDK", dependencies: ["TernCore", "TernWire"], swiftSettings: settings),
    .testTarget(
      name: "TernSDKTests",
      dependencies: [
        "TernCore",
        "TernSDK",
        "TernWire",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ],
      swiftSettings: settings
    ),
    .target(name: "TernWire", swiftSettings: settings),
    .testTarget(
      name: "TernWireTests",
      dependencies: [
        "TernWire",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ],
      resources: [.copy("Fixtures")],
      swiftSettings: settings
    ),
  ],
  swiftLanguageModes: [.v6]
)
