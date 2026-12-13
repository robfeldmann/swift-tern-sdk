---
okf_version: '0.2'
---

# Plans

- [Plans](plans.md): every plan by stage (active, planned, proposed, done), rendered from the plans' frontmatter.

# Work

- [Start the package](plans/start-the-package.md): the repository's tooling, `TernWire`, and its tests.
- [Give a test on the Windows runner its own time](plans/give-a-test-on-the-windows-runner-its-own-time.md): proposed; on CI's Windows runner every test starts at once and a test of microseconds reports 20 seconds or more.
- [Run an SDK program natively on an iPhone](plans/run-an-sdk-program-natively-on-an-iphone.md): a spike that runs the dashboard example inside an iPhone app with no terminal, drawn by swift-tsp's native views.
- [Make the repository ready for contributors](plans/make-the-repository-ready-for-contributors.md): proposed; a sample-code guide of its own and a check that teaches it, a contributing guide, a changelog with its process, and each contributor file Tessera has taken or declined.

# Guides

- [Adding a kind](guides/adding-a-kind.md): how a kind of the reference becomes a type of `TernSDK`, the files each page owns, the spans, keys and shared values its kinds take, their handlers kept beside the nodes, slots and ids, what no kind promises, and the test that compares a page with its recording.
- [API deprecation](guides/api-deprecation.md): how a public API that a release held is deprecated, removed and kept as an unavailable stub, before and after 1.0, where the old declarations live, and what a release says about them.
- [Ledger](guides/ledger.md): the list of every test Stencil's SDKs hold, which Swift test ports it or why none does, how a slice marks a test, and how a new release of the SDKs shows up.
- [Oracles](guides/oracles.md): the oracles that write the vector files the tests are held to, the pinned Stencil SDKs they call, and how to run, add or check one.
- [The Linux guest](guides/vms.md): the Lima guest the package's tests run in on this Mac, how it is made, where it lives, how a run uses it, and how to delete it.
- [The Windows guest](guides/windows-vm.md): the UTM guest the package's tests run in on this Mac, how it is added and provisioned, how a run uses it, and how to snapshot, stop and delete it.
- [Where the wire came from](guides/wire-origin.md): the swift-tsp commit `TernWire` and its tests were copied from, the differences that are allowed, and how to compare the copy with swift-tsp.
- [Toolchains and CI](guides/toolchains-and-ci.md): the Swift versions the package is built and tested with, the gate's two test runs, how shown sample code is held to compiled code, and what each CI job does.

# History

- [Log](log.md): date-grouped history of this workspace.
