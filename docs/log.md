# Log

## 2026-12-03

- Added the Windows guest (`vm:windows-*` tasks on UTM, `docs/guides/windows-vm.md`, the provisioning and test scripts for the guest).

## 2026-12-02

- Created the repository with its tooling (Swift 6.3.3 with a second test run on 6.4, SwiftLint, swift-format, hk, the docs workspace, a CI workflow), `TernWire`, and the wire's tests.
- Added the Linux guest (`vm:linux-*` tasks on Lima, `docs/guides/vms.md`), `focus:watch`, and a Linux-safe listing of the tests' fixture folders.
- Added the oracles' harness: the pinned checkout of Stencil's SDKs, `mise run oracles`, the reconciler's pairs as the first vector file, and the check that vectors are well formed.
- Ran each oracle on an export of the pinned commit, in a scrubbed environment, and added `mise run oracles` to CI's lint job.
