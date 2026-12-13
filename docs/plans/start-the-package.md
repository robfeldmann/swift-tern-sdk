---
type: plan
stage: done
completed: 2026-12-13
created: 2026-12-02
order: 1
description: The package's tooling, the wire in TernWire, and the wire's tests
---

# Start the package

Goal: a Swift package with the wire as `TernWire`, a gate that passes with Swift 6.3 and 6.4, and CI written for macOS, Ubuntu, Windows, the Static Linux SDK and WebAssembly.

## Progress

- [x] 1 The tooling: mise, hk, the gate, the docs workspace, the CI workflow
- [x] 2 `TernWire`, with the one change Swift 6.3 needs
- [x] 3 The wire's tests, with the JSON test suite and the elements recordings
- [x] 4 The CI workflow run on GitHub
  - `.github/workflows/ci.yml` runs on each push to `main` and passes.
- [x] 5 `TernCore`: the reconciler and a program's session as a value
- [x] 6 `TernSDK`: what a program's author imports
  - Steps 5 and 6 were built under swift-tsp's plan "Build a Swift SDK for Tern programs", which holds their record; both ship in the tag `0.6.0`.

**Next:** nothing in this plan.

## Decisions

- 2026-12-02 The wire's types keep their names (`TSPProtocol` among them): the module is `TernWire`, and the protocol is still TSP.
- 2026-12-02 The gate runs the tests with Swift 6.3 (the floor) and with Swift 6.4, in separate build folders.
- 2026-12-03 An event or a reply with a field that does not fit it is kept whole as an unknown one, never an error: a missing field as the TypeScript SDK keeps it, a field of the wrong type as the Rust SDK keeps it. Only a body that is not an object is an error.
- 2026-12-03 `sf` is required on every event the reference says carries one, except `resize` and `visible`, which omp's wire types, the Rust SDK and the TypeScript SDK read without it.
- 2026-12-03 A `hello` reply with a field missing is read with the field absent, and written back without it: no default is written in, so a recording encodes again to the bytes it came from. A `cell` that does not fit costs only the `cell`, in a `hello` reply and in a `resize` event.
- 2026-12-03 `plain` follows the Rust SDK on every line of its text: where the Go, Python or TypeScript SDK writes another (a bar's width, a rule's glyph, a list's marks, times, a meter of parts alone), Swift writes Rust's, and a port's test of the other text is `not applicable` in the ledger when its subject is that text.

## Outcome

The repository has its tooling, its gate and a CI workflow that passes on GitHub, and ships `TernWire`, `TernCore` and `TernSDK`, tagged `0.6.0`. The wire and its tests were built here; the reconciler, the session and the SDK were built under swift-tsp's plan "Build a Swift SDK for Tern programs".
