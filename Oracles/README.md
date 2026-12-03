# Oracles

An oracle is a small program that calls Stencil's own SDK on fixed inputs and writes what the SDK returns as a vector file in `Tests/Vectors/`. The Swift tests are held to those files.

A vector file is never edited by hand. `mise run oracles` runs every oracle on an export of the SDK commit `scripts/config/tern-sdk.json` pins and fails, naming the file and its first differing line, when a committed vector differs; `mise run oracles -- --write` writes them again.

An oracle is added by writing its program in a folder named for its language, registering it in `scripts/oracles.py` and `scripts/check-vectors.py`, and writing its vector. [The guide](../docs/guides/oracles.md) has the steps.

| Program                             | Vector                                               |
| ----------------------------------- | ---------------------------------------------------- |
| `rust/input-items.rs`               | `Tests/Vectors/input-items.jsonl`                    |
| `rust/key-decodings.rs`             | `Tests/Vectors/key-decodings-rust.jsonl`             |
| `rust/plain-text.rs`                | `Tests/Vectors/plain-text-rust.jsonl`                |
| `rust/reconciler-cases.rs`          | `Tests/Vectors/reconciler-cases-rust.jsonl`          |
| `rust/reconciler-pairs.rs`          | `Tests/Vectors/reconciler-rust-pairs.jsonl`          |
| `rust/session-transcripts.rs`       | `Tests/Vectors/session-transcripts-rust.jsonl`       |
| `rust/wire-chunks.rs`               | `Tests/Vectors/wire-chunks.jsonl`                    |
| `typescript/elements-documents.ts`  | `Tests/Vectors/elements-documents.jsonl`             |
| `typescript/key-decodings.ts`       | `Tests/Vectors/key-decodings-typescript.jsonl`       |
| `typescript/plain-text.ts`          | `Tests/Vectors/plain-text-typescript.jsonl`          |
| `typescript/reconciler-cases.ts`    | `Tests/Vectors/reconciler-cases-typescript.jsonl`    |
| `typescript/reconciler-pairs.ts`    | `Tests/Vectors/reconciler-pairs.jsonl`               |
| `typescript/session-transcripts.ts` | `Tests/Vectors/session-transcripts-typescript.jsonl` |

The Rust programs are the binaries of one Cargo package, `rust/Cargo.toml`, with its own `Cargo.lock`; `rust/common.rs` holds what they share.

`key-inputs.json` holds the cases both `key-decodings` programs read (each with its name, its group, the port a Swift test follows there (`follow`) and its chunks of bytes) and the chords `Key::is` is asked about.

`reconciler-cases.json` holds the hand-built views both `reconciler-cases` programs read, each case with its name and its group.

`plain-cases.json` holds the hand-built views both `plain-text` programs read, each case with its name, its group, the port a Swift test follows there (`follow`), optionally its widths (`cols`) and its view.

`session-scripts.json` holds the scripts both session oracles play, each with its name, the port a Swift test follows there (`follow`) and its steps.
