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
    .library(name: "TernWire", targets: ["TernWire"])
  ],
  targets: [
    .target(name: "TernWire", swiftSettings: settings)
  ],
  swiftLanguageModes: [.v6]
)
