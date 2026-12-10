// swift-tools-version: 6.3

import PackageDescription

/// Warnings are errors in this package's own builds, which set the variable (mise.toml,
/// the CI workflow, the guests' scripts), and not in a client's: Xcode 26 gives a
/// dependency's targets `-suppress-warnings`, which the compiler refuses beside
/// `-warnings-as-errors` (docs/guides/toolchains-and-ci.md).
let warningsAsErrors: [SwiftSetting] =
  Context.environment["SWIFT_TERN_SDK_WARNINGS_AS_ERRORS", default: ""].isEmpty
  ? [] : [.treatAllWarnings(as: .error)]

/// What every target builds with: no unsafe constructs, no warnings (in the package's own
/// builds), and the language's upcoming defaults.
let settings: [SwiftSetting] =
  [
    .strictMemorySafety(),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
  ] + warningsAsErrors

/// What the targets that call `CTernTty` add: Swift 6.3 imports its counted buffers as a
/// `Span` only with this feature (Swift 6.4 always does), so only the systems that build
/// `CTernTty` take it. With Xcode's explicit modules, Swift 6.3 sometimes fails to build
/// Swift Testing for a target that has the feature (docs/guides/toolchains-and-ci.md), so
/// no target of an iOS build has it.
let ttySettings: [SwiftSetting] = [
  .enableExperimentalFeature(
    "SafeInteropWrappers", .when(platforms: [.macOS, .linux, .windows]))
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
    // The counter of `core-example` on `TernSDK`, as a program's author writes it: not a
    // product.
    .executableTarget(
      name: "tty-example",
      dependencies: ["TernSDK"],
      path: "Examples/tty-example",
      swiftSettings: settings
    ),
    // The "Which size?" form of the `ask` example on `TernSDK`, as a program's author
    // writes it: not a product.
    .executableTarget(
      name: "ask",
      dependencies: ["TernSDK"],
      path: "Examples/ask",
      swiftSettings: settings
    ),
    .testTarget(
      name: "AskExampleTests",
      dependencies: [
        "ask",
        "TernSDK",
        "TernWire",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ] + issueReportingTestSupport,
      path: "Tests/Examples/ask",
      swiftSettings: settings
    ),
    // The chat of the TypeScript SDK's `chat` example on `TernSDK` alone: not a product.
    .executableTarget(
      name: "chat",
      dependencies: ["TernSDK"],
      path: "Examples/chat",
      swiftSettings: settings
    ),
    .testTarget(
      name: "ChatExampleTests",
      dependencies: [
        "chat",
        "TernSDK",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ] + issueReportingTestSupport,
      path: "Tests/Examples/chat",
      swiftSettings: settings
    ),
    // The dashboard of the TypeScript SDK's `dashboard` example on `TernSDK` alone: not a
    // product.
    .executableTarget(
      name: "dashboard",
      dependencies: ["TernSDK", "ExampleSupport"],
      path: "Examples/dashboard",
      swiftSettings: settings
    ),
    .testTarget(
      name: "DashboardExampleTests",
      dependencies: [
        "dashboard",
        "ExampleSupport",
        "TernSDK",
        "TernSDKTesting",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ] + issueReportingTestSupport,
      path: "Tests/Examples/dashboard",
      swiftSettings: settings
    ),
    // The current folder as a `table` on `TernSDK`, as a program's author writes it: not a
    // product.
    .executableTarget(
      name: "table",
      dependencies: ["TernSDK"],
      path: "Examples/table",
      swiftSettings: settings
    ),
    .testTarget(
      name: "TableExampleTests",
      dependencies: [
        "table",
        "TernCore",
        "TernSDK",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ] + issueReportingTestSupport,
      path: "Tests/Examples/table",
      swiftSettings: settings
    ),
    // The build of the TypeScript SDK's `progress` example on `TernSDK`: not a product.
    .executableTarget(
      name: "progress",
      dependencies: ["TernSDK", "ExampleSupport"],
      path: "Examples/progress",
      swiftSettings: settings
    ),
    .testTarget(
      name: "ProgressExampleTests",
      dependencies: [
        "progress",
        "ExampleSupport",
        "TernCore",
        "TernSDK",
        "TernSDKTesting",
        "TernWire",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ] + issueReportingTestSupport,
      path: "Tests/Examples/progress",
      swiftSettings: settings
    ),
    // The clock and random numbers the examples read, as `scripts/examples/clock.ts` pins
    // them: a library, not a product, and not on `TernSDK`.
    .target(
      name: "ExampleSupport",
      path: "Examples/ExampleSupport",
      swiftSettings: settings
    ),
    .testTarget(
      name: "ExampleSupportTests",
      dependencies: ["ExampleSupport"],
      path: "Tests/Examples/support",
      swiftSettings: settings
    ),
    .target(name: "TernCore", dependencies: ["TernWire"], swiftSettings: settings),
    .testTarget(
      name: "TernCoreTests",
      dependencies: [
        "TernComputeBound",
        "TernCore",
        "TernGrowth",
        "TernScripts",
        "TernWire",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ] + issueReportingTestSupport,
      swiftSettings: settings
    ),
    // The trait of the tests of `TernSDK` and `TernWire` that compute for long without
    // suspending, which runs each off the cooperative pool at utility priority: not a
    // product.
    .target(
      name: "TernComputeBound", path: "Tests/TernComputeBound", swiftSettings: settings),
    // The check of the size tests of `TernCore` and `TernWire`, that a body takes time
    // that grows with its size, not its square: not a product.
    .target(name: "TernGrowth", path: "Tests/TernGrowth", swiftSettings: settings),
    // The oracle's session scripts and the reconciler's vectors, read and played, for the
    // tests of `TernCore` and `TernSDK`: not a product.
    .target(
      name: "TernScripts",
      dependencies: [
        "TernCore",
        "TernWire",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ],
      path: "Tests/TernScripts",
      swiftSettings: settings
    ),
    .target(
      name: "TernSDK",
      dependencies: [
        "TernCore",
        "TernWire",
        .target(
          name: "CTernTty", condition: .when(platforms: [.macOS, .linux, .windows])),
      ],
      swiftSettings: settings + ttySettings
    ),
    // The tty's system calls, which Swift calls with counted buffers and no `unsafe`:
    // the SDK's one C target, and only the systems that have a terminal build it. Its
    // tests' hooks are built only in a debug build, and declared in a target of their own
    // that only the tests depend on, as a Swift client never sees this target's defines.
    .target(
      name: "CTernTty",
      cSettings: [.define("TERN_TTY_TEST_HOOKS", .when(configuration: .debug))]
    ),
    .target(name: "CTernTtyTestHooks"),
    .testTarget(
      name: "TernSDKTests",
      dependencies: [
        "TernComputeBound",
        "TernCore",
        "TernScripts",
        "TernSDK",
        "TernSDKTesting",
        "TernWire",
        .target(
          name: "CTernTty", condition: .when(platforms: [.macOS, .linux, .windows])),
        .target(
          name: "CTernTtyTestHooks", condition: .when(platforms: [.macOS, .linux])),
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ] + issueReportingTestSupport,
      swiftSettings: settings + ttySettings
    ),
    // A scripted terminal and a clock its tests move, for the tests of `TernSDK`'s
    // terminal: not a product.
    .target(name: "TernSDKTesting", dependencies: ["TernSDK"], swiftSettings: settings),
    .target(name: "TernWire", swiftSettings: settings),
    .testTarget(
      name: "TernWireTests",
      dependencies: [
        "TernComputeBound",
        "TernGrowth",
        "TernWire",
        .product(name: "CustomDump", package: "swift-custom-dump"),
      ] + issueReportingTestSupport,
      resources: [.copy("Fixtures")],
      swiftSettings: settings
    ),
  ],
  swiftLanguageModes: [.v6]
)
