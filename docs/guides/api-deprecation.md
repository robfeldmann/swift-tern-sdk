---
type: guide
description: How a public API that a release held is deprecated, removed and kept as an unavailable stub, before and after 1.0, where the old declarations live, what a release says about them, and the package-trait option for staging a major release
---

# API deprecation

## The rule

A public API that a release held leaves the package in three steps: it is deprecated, then removed with an `unavailable` stub left in its place, then the stub is deleted at the next major release. A replacement always ships no later than the deprecation, so every deprecation warning names something the caller can move to today.

| Step               | Before 1.0 | From 1.0 | Spelling                                                                                         |
| ------------------ | ---------- | -------- | ------------------------------------------------------------------------------------------------ |
| Deprecated         | `0.N`      | `1.x`    | `@available(*, deprecated, renamed: "…")`, or `message:` when there is no one-to-one replacement |
| Removed, stub kept | `0.N+1`    | `2.0`    | `@available(*, unavailable, renamed: "…")`, or `message:`                                        |
| Stub deleted       | `1.0`      | `3.0`    | none                                                                                             |

Before 1.0 a deprecation lasts one minor release: SemVer lets a `0.x` minor release break callers, and the README asks a client to depend on one minor version at a time, so the following minor release removes the API. From 1.0, deprecations land in minor releases and removals only in major releases. In both eras the stub survives until the next major release, so a caller who skips releases still gets a compile error with a fix-it instead of "cannot find in scope", and each major release starts from a clean surface.

## What it covers

- A public declaration of a product (`TernWire`, `TernCore`, `TernSDK`) that a tagged release held. A declaration no tag has held yet changes freely: it is renamed in place, with every caller, and leaves nothing behind.
- A rename, a removal, a changed label and a changed result type: each is a new declaration beside a deprecated old one.
- Not a change of behavior under the same declaration, which no attribute can mark: the release's section of `MIGRATING.md` says it, and the declaration's documentation comment says what it does now.
- Not the targets that are not products (`TernSDKTesting`, `ExampleSupport`, the examples), and not the wire's bytes, which the protocol's reference decides.

## What cannot be staged

Some changes have no deprecated step, because Swift refuses the old declaration beside the new one or breaks the caller anyway. Each is a breaking change: before 1.0 it lands in a minor release, from 1.0 only in a major one, and the release's section of `MIGRATING.md` says what to write instead.

- A case added to a public enum, or renamed: a caller's exhaustive `switch` stops building whether or not the old case stays, deprecated. A removed or renamed case stays in the enum's own body as an `unavailable` case, which a `switch` need not name, since a case cannot be declared in another file.
- A changed thrown error type: two declarations that differ only in what they throw are a redeclaration. The new one takes a new name or label, or the change is made in place.
- A changed parameter type under the same name and labels, where a literal argument still picks the old declaration even when it is disfavored. The new one takes a new name or label.
- A requirement added to or removed from a public protocol.

## Spelling

- Deprecations are hard: `@available(*, deprecated, …)`, which warns on every platform. Platform-specific soft deprecation (`@available(macOS, deprecated: 9999, …)`) is not used, because the package builds on Linux, Windows and WebAssembly, where it is ignored.
- Prefer `renamed:` whenever the replacement is a direct substitution, since it drives Xcode's fix-it. Otherwise `message:` names the replacement in single quotes and the release whose section of `MIGRATING.md` covers it.
- An `unavailable` stub keeps the old signature (a `typealias` where the old declaration was a type), so the fix-it and the documentation stay correct. A deprecated or unavailable declaration that differs from its replacement only in its result type takes `@_disfavoredOverload`, so a call that names no type picks the replacement.
- A use of a deprecated declaration is a warning, and so an error in the package's own build: the package's sources, examples and tests move to the replacement in the change that deprecates. A test that must still call the old declaration, to hold what it does until it is removed, is itself marked `@available(*, deprecated)`, inside which the call does not warn.
- `TernWire` and `TernCore` also build for Embedded Swift, so a deprecated declaration and its stub there keep to what `AGENTS.md` asks of those modules, such as passing no key path.

## Where old API lives

- Each module keeps its old API, the declarations deprecated or made unavailable by this rule, in one file, `Sources/<Module>/Deprecations.swift`, grouped newest first under a banner naming the release that deprecated them: `// NB: Deprecated in 0.5.0:`. Deleting stubs at a major release is deleting banner sections. An `unavailable` declaration that is there to report a mistake, as the closure overloads of `ClosureHandlers.swift` are, is not old API and stays where it is.
- The declaration keeps its documentation comment, so the symbol still says what it did.
- A module with a documentation catalog lists its old API on its landing page, under a last topic group, `Deprecated`, so that the declarations leave the groups a reader starts from: `TernSDK`'s is `Sources/TernSDK/TernSDK.docc/TernSDK.md`, which has no such group while the module has no old API. A declaration deprecated to report a mistake, as `CalendarView`'s `frame(minWidth:minHeight:maxWidth:maxHeight:)` is, is not old API and stays on its kind's page. `TernWire` and `TernCore` have no catalog, so their old API is listed nowhere but in `Deprecations.swift`.

## What a release says

- `MIGRATING.md`, at the repository's root and linked from the README's Installation section, has a section for each release that deprecates, removes or breaks API, newest first. Each API has a part of its own there with the code before and after; a reader who skipped releases follows the sections from the oldest they have not yet applied. A section stays after its stubs are deleted.
- The release's annotated tag lists each deprecation under `Deprecated` and each removal under `Removed`, and names `MIGRATING.md`.

## Package traits for staging a major release

The package does not use package traits for deprecation. When a major release needs a long lead-in, a trait can let callers opt into its deprecations early, as the Composable Architecture does for 2.0:

``` swift
#if TernSDK2Deprecations
  @available(*, deprecated, message: "Use 'NewThing' instead")
#endif
public func oldThing() { … }
```

Callers opt in with `traits: ["TernSDK2Deprecations"]` on the package dependency. The trait is meant to stay on, so new deprecations surface as they ship. A second trait can hold deprecations that need extra overloads, which slow type-checking, for callers to enable only while migrating. Without the trait the API is deprecated only in the documentation: the Composable Architecture's `deprecated: 9999` fallback is left out, because it would mark the API only on Apple's platforms. Traits need `swift-tools-version: 6.1`, which the manifest already exceeds.

## Why

The ladder and its file layout follow [the Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture), which has deprecated and removed API through many minor releases and a major one with one set of mechanics. The departures are deliberate. Before 1.0, a single minor release of hard deprecation costs about as little as breaking callers outright while still handing them fix-its, and it exercises the same file, banners and guides that 1.0 will use. Stubs are cheap and help exactly the callers who upgrade rarely, so they stay until the next major release. Soft deprecation is dropped because it only reaches Apple's platforms.
