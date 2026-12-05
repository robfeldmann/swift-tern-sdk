// swift-tools-version: 6.3

import PackageDescription

/// A program that uses `TernWire` and `TernCore` the way an Embedded Swift client does,
/// built by `scripts/build-wasm.sh` with the Swift SDK for WebAssembly's embedded
/// variant and with no other. It is not part of the package at the repository's root.
/// A library builds without linking, and Embedded Swift specialises generic code in the
/// client, so only a program shows what a client must link.
let package = Package(
  name: "embedded-client",
  // Named, since a path dependency's identity is its folder's name, which a checkout may
  // change.
  dependencies: [.package(name: "swift-tern-sdk", path: "../..")],
  targets: [
    .executableTarget(
      name: "embedded-client",
      dependencies: [
        .product(name: "TernCore", package: "swift-tern-sdk"),
        .product(name: "TernWire", package: "swift-tern-sdk"),
      ],
      swiftSettings: [.strictMemorySafety(), .treatAllWarnings(as: .error)],
      // `String`'s comparison and hashing read Unicode data that Embedded Swift keeps in
      // a library of its own, which the linker does not add.
      linkerSettings: [.linkedLibrary("swiftUnicodeDataTables")]
    )
  ],
  swiftLanguageModes: [.v6]
)
