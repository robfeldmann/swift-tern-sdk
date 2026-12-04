# AGENTS.md

A Swift package for the program's half of the Tern Surface Protocol (TSP): the wire, and what a program needs to describe an interface and run a session. Unofficial, and not affiliated with Stencil. Be concise; load only the context a task needs.

- Tools come from `mise install` (`mise.toml`). In a shell where mise is not activated, run tools as `mise exec -- <tool>` and tasks as `mise run <task>`. Swift is the Xcode that `DEVELOPER_DIR` in `mise.toml` selects: Xcode 26.6, which ships Swift 6.3.3 (`.swift-version`), the floor. `mise run test-swift-6.4` runs the tests with Xcode 27.2, which ships Swift 6.4.
- The protocol's reference is <https://docs.stencil.so/tern/protocol/> and <https://docs.stencil.so/tern/elements/>; every page is also Markdown at the same address ending in `.md`. Where this package and the reference disagree, the reference wins, and a recording of a real program wins over both.
- `AGENTS.local.md` at the repository root, when it exists, lists this machine's read-only references. It is ignored by Git.

## What lives where

- `Sources/TernWire/`: the wire: messages, nodes, frame operations, events, and the framing that carries them on a pty. It imports nothing, except CryptoKit on Apple's platforms, which hashes a blob for its id; elsewhere a Swift implementation of SHA-256 does. It and its tests, fixtures included, began as copies of swift-tsp's `TSPWire` and `TSPWireTests`, and are changed here alone, since swift-tsp now depends on this package's wire; `scripts/config/wire-origin.json` names the commit they came from, the renames, and each difference from it that is allowed (`docs/guides/wire-origin.md`).
- `Sources/TernCore/`: the reconciler: a view of the wire's nodes (`SurfaceRegions`) becomes a `ReconciledDocument`, with every id derived from keys and places as the Rust SDK's `reconcile::Doc` derives them, and two documents the frame operations between them; `Reconciler` holds a surface's last view. It imports nothing but `TernWire`, and names no type `View`, `Key`, `Session`, `Surface`, `Node` or `Input`, which a framework of its own or `TernSDK` may.
- `Tests/TernCoreTests/`: the reconciler held to the vectors in `Tests/Vectors/` (`reconciler-*.jsonl`; which case groups a test holds, and why it leaves out the rest, is in `ReconcilerVectorTests`) and the ports of the SDKs' reconciler tests.
- `Tests/TernWireTests/`: Swift Testing suites. `Fixtures/` holds the JSON test suite (`JSONTestSuite/`, with its notice in `THIRD_PARTY_NOTICES.md`) and recordings of the elements program, sample data sent on the Tern TypeScript SDK, as `<name>.jsonl` and `<name>.raw` (the folder's `README.md` says what each is). No recording of a real session is kept here.
- `Oracles/`: the oracles, small programs that call Stencil's own SDKs, at the commit `scripts/config/tern-sdk.json` pins, and write the vector files in `Tests/Vectors/` that the tests are held to (`docs/guides/oracles.md`): TypeScript ones run with Bun and Rust ones, one Cargo package with a committed `Cargo.lock`, built with the Rust toolchain, both pinned in `mise.toml`; `reconciler-cases.json` is the one file of cases the two reconciler oracles read, and `session-scripts.json` holds the scripts the session oracles play, each naming the port a Swift test follows there. A vector is never edited by hand to make a test pass: `mise run oracles` compares each with a fresh run, and `mise run oracles -- --write` writes it again, so a change shows as a diff. `.tools/` (ignored) holds the fetched SDKs as an object store and the Rust oracles' crates; every run exports the pinned commit into a temporary folder and builds and runs the oracles there in a scrubbed environment.
- `Tests/ledger.tsv`: the ledger, one line for each test of Stencil's SDKs at the pinned commit (every test of the Rust, Python, Go and TypeScript SDKs), with the slice of the SDK's plan that ports it and its status: `pending`, `ported` (the name of a Swift test that runs) or `not applicable` (a reason). `mise run ledger` fails for a port test with no line, and `mise run ledger -- --through N` while a slice up to N has a pending test (`docs/guides/ledger.md`).
- `docs/`: project memory, an IWE workspace mapped by `docs/index.md`: `guides/` (how a part of the system is used), `plans/` (one plan per piece of work) and `log.md`.
- `hk.pkl`: the checks and fixes; `mise-tasks/`: every task (`mise tasks` lists them).
- `scripts/`: `swift-format.sh`, `check-iwe.py` and `check-vectors.py`, which the checks run; `oracles.py`, which `mise run oracles` runs; `ledger.py`, which `mise run ledger` runs after its own tests, `test-ledger.py`; `compare-wire.py`, which `mise run wire:compare -- --source <swift-tsp folder>` runs (not part of the gate: it needs swift-tsp), and its tests, `test-compare-wire.py`, which `mise run wire:test` runs as part of the gate; and `build-static-linux.sh`, `build-wasm.sh` and `install-swift-sdk.sh`, which CI runs and `scripts/config/swift-sdks.json` pins.
- `scripts/vm.py` and `scripts/config/lima/swift-tern-sdk-linux.yaml`: the Lima Linux guest the `vm:linux-*` tasks use (`docs/guides/vms.md`), and the UTM Windows guest the `vm:windows-*` tasks use with `scripts/provision-windows-vm.ps1` and `scripts/run-windows-tests.ps1` (`docs/guides/windows-vm.md`); `scripts/frontmost-watch.swift` is what `mise run focus:watch -- <command>` runs; `scripts/utm-automation.swift` checks, without a prompt, whether the app running a task may control UTM; `scripts/config/windows-vm.json` pins what the provisioning script downloads; `scripts/test-vm.py` tests the script's pure functions (`mise run test-scripts`, part of the gate).
- `.github/`: the workflow and the action that selects a toolchain.

## Swift

- Swift 6 language mode, for macOS and iOS 26 and later, on a floor of Swift 6.3. Every target builds with the `settings` in `Package.swift`: strict memory safety, warnings as errors, and the language's upcoming defaults. A new target takes the same settings. A Swift 6.3 manifest accepts them all.
- Use what the language now offers for safety before anything older: typed throws (`throws(FramingError)`, never `any Error` in a public signature), `Span` for borrowed bytes, `~Copyable` for a value with one owner, `sending` for a real transfer of ownership. Prove a compiler claim with `swift build`, never `-typecheck`.
- Below Swift 6.4 a noncopyable type cannot conform to `Equatable`: each such conformance sits behind `#if compiler(>=6.4)`, and no test compares two noncopyable values with `==`.
- Stateful types are values with synchronous logic whose effects are data: the bytes to write and the inputs to handle are return values. `TernWire` and `TernCore` declare no actor, no `Task`, no lock and no `async` function, read no clock and no environment. Never add `Sendable`, `@unchecked Sendable`, `nonisolated(unsafe)` or a lock to make code compile; that pressure means the design is wrong.
- Read a build's warnings; the flag misses some. `.treatAllWarnings(as: .error)` does not fail a build on an isolation diagnostic the compiler limits to a warning, so search a gate's output for `warning:` and fix each at its cause.
- Bytes are borrowed: they come in as `Span<UInt8>`, with an array overload for convenience, and never through an unsafe pointer. No code is `unsafe`.
- The protocol grows: an unknown node kind, prop, frame operation, verb or event is kept or skipped, never an error that stops a session.
- `TernWire` imports nothing (`ImportBoundaryTests` reads every import of its sources), except `CryptoKit` in `CryptoKitSHA256.swift`, inside `#if canImport(CryptoKit)`, where it hashes a blob for its id on Apple's platforms; elsewhere the Swift `SwiftSHA256` does, and both are held to the same vectors on a Mac. It passes no key path, so it keeps building for Embedded Swift, though nothing is promised there.
- `TernCore` imports nothing but `TernWire`, which `ImportBoundaryTests` holds as it holds `TernWire`. It compares strings by their scalars, never with `==` on `String` or `JSONValue`, which compare by canonical equivalence and would hide a change both SDKs send.
- Public types are `Equatable` where Swift allows, with no force unwrapping. Every public declaration has a documentation comment that says what it is in the protocol's terms.
- Swift Testing tests use backticked, sentence-style names (``func `a chunked frame joins before it decodes`()``). Prefer direct `#expect` for scalars.
- Sort protocol conformances alphabetically (`Equatable, Sendable`). Code keeps swift-format's 90-column width; no file header comments.

## Docs process

- Search the docs at the start of a task, from `docs/`: `iwe find --fuzzy <terms> --lexical <terms>`, then `iwe retrieve -k <key>`.
- Plans live in `docs/plans/<slug>.md` and follow `docs/.iwe/schemas/plan.yaml`. Track a plan's state in its frontmatter (`stage`, `order`, `description`, `completed`), keep its Progress and `Next:` line current, and record Decisions and Discoveries in it as they happen. Add a dated line to `docs/log.md` for each meaningful change.
- Guides live in `docs/guides/<slug>.md` and follow `docs/.iwe/schemas/guide.yaml` (`type: guide`, an optional `description`).
- Markdown prose is one paragraph per line; relative `.md` links; no raw HTML. Lists whose order carries no meaning are sorted alphabetically; comparisons are tables. Durable docs describe the system as it is, not its history.

## The gate

1. `mise run quality:format` applies every fix (SwiftLint `--fix`, swift-format, rumdl, taplo, `iwe normalize`). Spelling is checked, never rewritten.
2. `mise run check` runs the oracles against the committed vectors (the first run fetches the pinned SDKs, and no later run needs the network; CI runs it too), the ledger of the ports' tests, the tests of `scripts/vm.py`'s pure functions, the tests with Swift 6.3 and with Swift 6.4 side by side, each in a build folder of its own, then every check on every file in strict mode. Each test run fails unless `swift --version` names its compiler.

While iterating, `mise run test -- --filter <name>` runs some tests and `hk check` the checks on changed files. `mise run vm:linux-check` runs the tests in the Linux guest (`vm:linux-check-swift-6.4` with Swift 6.4; the guide says how the guest is made and deleted), and `mise run vm:windows-check` the tests in the Windows guest; neither is part of the gate. `mise run setup:hooks` installs the pre-commit hook and opts in to the Conventional Commits hook.

## Commits

- Commit only when asked, and only after the gate passes.
- Subjects use Conventional Commits (`type(scope): description`; types `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, `test`).
- Never commit secrets or machine-local files (`mise.local.toml`, `AGENTS.local.md`, `.env`), and never a recording of a private session: a fixture holds only what a throwaway program sent with sample data of its own.

## Safety

- A `vm:` task starts a virtual machine on this Mac, never an app on screen. Run it through `mise run focus:watch -- <command>`: it exits 70 when the frontmost app changed while the command ran. Rerun a `vm:linux-*` task once; never retry a `vm:windows-*` task that failed.
- An agent starts the Windows guest only before a milestone's review, and then at night, when nobody is using the Mac; between milestones CI alone proves Windows. The tasks that can start or activate UTM, `vm:windows-start`, `-stop`, `-provision`, `-push`, `-check` and `-ssh`, always run through `focus:watch`; `vm:status`, `vm:windows-ip`, `-snapshot`, `-restore`, `-create` and `-delete` send UTM nothing. A start that stops for a missing Automation grant, or for anything else, is reported to the person who started the agent, not retried. An agent never runs `mise run vm:windows-grant`: it shows a macOS prompt, and is a person's step, once.
- The gate never starts a program outside this package and never reads anyone's sessions.
- Keep credentials, private identities, host names and employer or client details out of files, fixtures and output.
