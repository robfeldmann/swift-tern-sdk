---
type: plan
stage: active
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
- [ ] 4 The CI workflow run on GitHub
- [ ] 5 `TernCore`: the reconciler and a program's session as a value
- [ ] 6 `TernSDK`: what a program's author imports

**Next:** step 4 waits for a repository on GitHub.

## Decisions

- 2026-12-02 The wire's types keep their names (`TSPProtocol` among them): the module is `TernWire`, and the protocol is still TSP.
- 2026-12-02 The gate runs the tests with Swift 6.3 (the floor) and with Swift 6.4, in separate build folders.
