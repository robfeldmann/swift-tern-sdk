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

// What a test target links so a failed `expectNoDifference` fails its test on Linux and
// Windows too: without it CustomDump's issue never reaches Swift Testing there, and is
// only printed. An Apple platform finds Swift Testing without it, and building the product
// there warns of its older deployment target, so the manifest names it only on a host
// that needs it. The product is taken from the package CustomDump itself names with Swift
// 6.3, which with Swift 6.4 passes on the one of swift-issue-reporting; naming that
// package here gives Swift 6.3 two packages with the same targets.
#if os(Linux) || os(Windows)
  let issueReportingPackages: [Package.Dependency] = [
    .package(
      url: "https://github.com/pointfreeco/xctest-dynamic-overlay", from: "1.13.0")
  ]
  let issueReportingTestSupport: [Target.Dependency] = [
    .product(name: "IssueReportingTestSupport", package: "xctest-dynamic-overlay")
  ]
#else
  let issueReportingPackages: [Package.Dependency] = []
  let issueReportingTestSupport: [Target.Dependency] = []
#endif

let package = Package(
  name: "swift-tern-sdk",
  platforms: [
    .iOS(.v26),
    .macOS(.v26),
  ],
  products: [
    .library(name: "TernCore", targets: ["TernCore"]),
    .library(name: "TernSDK", targets: ["TernSDK"]),
    .library(name: "TernTerminal", targets: ["TernTerminal"]),
    .library(name: "TernWire", targets: ["TernWire"]),
  ],
  dependencies: [
    .package(url: "https://github.com/pointfreeco/swift-custom-dump", from: "1.7.3")
  ] + issueReportingPackages,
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
      ] + issueReportingTestSupport,
      swiftSettings: settings
    ),
    .target(
      name: "TernSDK", dependencies: ["TernCore", "TernTerminal", "TernWire"],
      swiftSettings: settings),
    .testTarget(
      name: "TernSDKTests",
      dependencies: [
        "TernCore",
        "TernSDK",
        "TernTerminal",
        "TernTerminalTesting",
        "TernWire",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ] + issueReportingTestSupport,
      swiftSettings: settings
    ),
    .target(
      name: "TernTerminal", dependencies: ["TernCore", "TernWire"],
      swiftSettings: settings),
    // A scripted terminal for the tests of `TernTerminal` and `TernSDK`: not a product.
    .target(
      name: "TernTerminalTesting", dependencies: ["TernTerminal"], swiftSettings: settings
    ),
    .testTarget(
      name: "TernTerminalTests",
      dependencies: [
        "TernTerminal",
        "TernTerminalTesting",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ] + issueReportingTestSupport,
      swiftSettings: settings
    ),
    .target(name: "TernWire", swiftSettings: settings),
    .testTarget(
      name: "TernWireTests",
      dependencies: [
        "TernWire",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ] + issueReportingTestSupport,
      resources: [.copy("Fixtures")],
      swiftSettings: settings
    ),
  ],
  swiftLanguageModes: [.v6]
)
