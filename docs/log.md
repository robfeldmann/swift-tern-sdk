# Log

## 2026-12-03

- Added the Windows guest (`vm:windows-*` tasks on UTM, `docs/guides/windows-vm.md`, the provisioning and test scripts for the guest).

## 2026-12-02

- Created the repository with its tooling (Swift 6.3.3 with a second test run on 6.4, SwiftLint, swift-format, hk, the docs workspace, a CI workflow), `TernWire`, and the wire's tests.
- Added the Linux guest (`vm:linux-*` tasks on Lima, `docs/guides/vms.md`), `focus:watch`, and a Linux-safe listing of the tests' fixture folders.
- Added the oracles' harness: the pinned checkout of Stencil's SDKs, `mise run oracles`, the reconciler's pairs as the first vector file, and the check that vectors are well formed.
- Ran each oracle on an export of the pinned commit, in a scrubbed environment, and added `mise run oracles` to CI's lint job.

## 2026-12-03

- Added the ledger of the ports' tests (`Tests/ledger.tsv`, `mise run ledger`, `docs/guides/ledger.md`): one line for each test of the Rust SDK and of the Python and Go regression files at the pinned commit, all `pending`, and a check, part of `mise run check`, that no port test goes unlisted.
- Widened the ledger to every test of every port (the Rust SDK's tests and doctests, the Python, Go and TypeScript SDKs' test files) and gave each non-Rust line the slice of the layer its test pins; a `ported` line now needs a Swift test that runs, one Swift test closes one line of a port, and each run prints the `not applicable` lines with their reasons.
- Added Rust oracles (Rust 1.100.1 pinned, crates fetched once and built offline in each run) and their vectors: the Rust wire's chunks at every `apc` limit (`wire-chunks.jsonl`) and the Rust input parser's items for fixed streams in fixed splits (`input-items.jsonl`).
- Hardened and widened the Rust oracles: the build is `--release` from only `Cargo.toml`, `Cargo.lock` and the programs, and stops on any `.cargo/config` Cargo would read; both files write bytes one way (UTF-8 text, else base64, long runs as repeated parts); `input-items.jsonl` gained C1 controls, CSI intermediates, ESC before other bytes, starts inside a message or a paste, parameter edge segments, a chunked pair and over-cap OSC 877 and clipboard messages, and `wire-chunks.jsonl` an `Encoder` whose limit changes.
- Added reconciler oracles: 517 hand-built cases (`Oracles/reconciler-cases.json`) through the TypeScript and the Rust SDK's reconciler (`reconciler-cases-typescript.jsonl`, `reconciler-cases-rust.jsonl`: ids, refusals and operations of each), and the Rust reconciler over the 144 pairs of `reconciler-pairs.jsonl` (`reconciler-rust-pairs.jsonl`, which `ORACLES` feeds from the TypeScript oracle's output of the same run). The two SDKs agree on all 144 pairs and differ on 187 of the cases byte for byte (183 ignoring the order of an object's keys and `1` against `1.0`), which the vectors keep for both; each case is in a group, and the guide says which port a Swift test of the group follows.
- Added the session transcripts: 59 scripts of calls, terminal input, waits and refused writes (`Oracles/session-scripts.json`), each naming the port a Swift test follows there, played against the Rust and the TypeScript SDK's `Session`, with what each did to its terminal, sent and handed the program after each step (`session-transcripts-rust.jsonl`, `session-transcripts-typescript.jsonl`); an oracle that may have lost a race with a session's 30 ms flush timer exits 3 and `mise run oracles` runs it again.
- Added the key decoders' vectors: 853 cases of bytes (`Oracles/key-inputs.json`) and their 4423 cuts through the Rust SDK's `keys::Decoder` and the TypeScript SDK's `KeyDecoder` (`key-decodings-rust.jsonl`, `key-decodings-typescript.jsonl`), with the keys each call returned and the decoder's `pending`, each case naming the port a Swift test follows; no port has a public decoder of the `OSC 5522` clipboard packet.
- Added the elements pages' documents (`elements-documents.jsonl`, nine recordings replayed into the document each leaves) and `plain`'s text of them and of 65 hand-built views (`Oracles/plain-cases.json`) at three widths through the Rust and the TypeScript SDK (`plain-text-rust.jsonl`, `plain-text-typescript.jsonl`); every line follows the Rust SDK, and the guide names the causes of the 234 lines where the ports differ.
