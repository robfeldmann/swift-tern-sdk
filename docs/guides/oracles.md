---
type: guide
description: The oracles that write the vector files the tests are held to, the pinned Stencil SDKs they call, and how to run, add or check one
---

# Oracles

An oracle is a small program that calls Stencil's own SDK on fixed inputs and writes what the SDK returns as a vector file. The Swift tests are held to those files, so a test never agrees only with what the same agent thought of. A vector is written by its oracle and never edited by hand: when it must change, the oracle or the pinned SDK changes and `mise run oracles -- --write` writes it again, so the change shows as a diff.

## The pin

`scripts/config/tern-sdk.json` names the SDKs' repository (<https://github.com/stencil-hq/tern-sdk>, MIT, folders `go`, `python`, `rust` and `typescript`) and the full hash of the commit this package follows. `scripts/oracles.py` fetches exactly that commit into `.tools/tern-sdk/<commit>.git/`, which Git ignores, and checks that the store holds it. The store is a bare repository, an object store with no work tree, so there is no checkout whose files could be edited, shadowed or hidden from Git.

Each run exports the pinned commit's tree into a temporary folder, copies `Oracles/` beside it, and runs every oracle there: its working folder and its `HOME` are folders of the run, and its environment is `PATH`, `HOME`, `LANG` and `TZ=UTC` and nothing else. A `BUN_OPTIONS` variable, a `bunfig.toml` at the repository's root or a git configuration therefore cannot change a vector. The temporary folder goes when the run ends.

Bun is pinned in `mise.toml` (`mise.lock` records it), and `scripts/oracles.py` refuses another version when an oracle runs with Bun, so the vectors do not move with the host's Bun. Rust is pinned there too (1.100.1, which builds the SDK's edition 2024): `scripts/oracles.py` asks the `rustc` mise puts on `PATH` for its toolchain folder, refuses one whose `rustc --version` names another version, and runs that toolchain's own `cargo` and `rustc` by path, so no rustup proxy, override file or host toolchain chooses later.

An oracle's installs and builds go in the run's own folder, never in the store. The Rust oracles are one Cargo package, `Oracles/rust/`, with its own committed `Cargo.lock`, because the SDK's `rust` folder tracks no lock file and its dependencies are caret ranges. The package depends on the exported SDK's crate (`tern-sdk`) by path, `../../sdk/rust`, which is the export only in the run's copy of `Oracles/`; each program checks at start that the SDK folder it is given is the one it was built against. Of `Oracles/rust/` a run copies only `Cargo.toml`, `Cargo.lock` and the `*.rs` programs. Every run builds the package with `cargo build --locked --offline --release` in a Cargo home and a target folder of the run, with an environment of `PATH`, `HOME`, `LANG`, `TZ`, `CARGO_HOME`, `CARGO_TARGET_DIR` and `RUSTC` and nothing else, so `RUSTFLAGS`, `RUSTC_WRAPPER`, any other `CARGO_*` variable and `~/.cargo` cannot reach the build. Cargo also reads configuration from the crate's folder and every folder above it, so `scripts/oracles.py` stops (exit 2), naming the file, when a `.cargo/config` or `.cargo/config.toml` sits in `Oracles/rust/`, in the run's copy of it or in any folder above that copy (on Linux with no `TMPDIR`, `/tmp/.cargo/config.toml` is one). During the build eight crates run build scripts (`libc`, `proc-macro2`, `quote`, `serde`, `serde_core`, `serde_json`, `thiserror`, `zmij`) and three are proc macros (`serde_derive`, `thiserror-impl`, `tracing-attributes`), all as the user and unsandboxed; the checksums in `Cargo.lock` bind each to its locked version. The SDK and the oracles call only the crate's public API (`wire::encode`, `wire::chunks`, `wire::Encoder`, `input::Parser`), so nothing of the SDK is copied or patched.

The crates `Cargo.lock` names are the one thing kept between runs: their downloads and the registry's index live in `.tools/rust/registry/` and are linked into each run's Cargo home. A run first tries `cargo fetch --locked --offline` and fetches with the network only when that fails, so the first run on a machine needs the network and no later one does. Cargo checks a crate's checksum when it downloads it but not when it unpacks one it already has, so `scripts/oracles.py` checks every kept crate against `Cargo.lock` first and stops (exit 2), naming the file, when one differs. Each run unpacks and builds every crate anew, which takes a few seconds.

The TypeScript oracles import the SDK's source only and need none of its packages, so they install nothing. Their only use of the network is the first fetch of the pin.

## Tasks

| Task                          | What it does                                                                                                     |
| ----------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| `mise run check`              | Runs `oracles` with the tests, then every check, among them `scripts/check-vectors.py`                           |
| `mise run oracles`            | Fetches the pin if absent, runs every oracle in a temporary folder, and compares each file with `Tests/Vectors/` |
| `mise run oracles -- --write` | Replaces the committed vectors with what the oracles write                                                       |

`oracles` exits 0 when every file is identical and no file of `Tests/Vectors/` lacks an oracle. It exits 1 naming the file and its first differing line, a committed file that is missing, or a file no oracle writes (`--write` reports that file too), and 2 when the harness cannot run: a pin that names a commit the repository does not have, a failed fetch, another Bun or Rust, a kept crate that is not the one `Cargo.lock` names, a build that fails.

The gate runs `oracles`, so a fresh checkout needs the network once, for the first fetch of the pin and of the crates. The alternative is a gate step that runs only when the store already exists and says so when it skips; it would never need the network, and it would also never catch a vector that drifted on a machine that has not fetched.

CI runs `mise run oracles` in the lint job, after the checks, and fetches the pin and the crates there on every run; `mise-action` installs the Rust that `mise.toml` pins with the other tools. CI has not run on GitHub yet, so that step is unproven ([Toolchains and CI](toolchains-and-ci.md)).

`scripts/check-vectors.py` needs neither the SDK nor Bun nor Rust and runs in every `hk` check, so in the lint job too. It checks only that each file an oracle writes is well formed: it ends in a newline, has the number of lines the oracle is given, and each line is compact JSON of the shape the oracle writes. It cannot tell a vector edited by hand to another well formed value from one an oracle wrote; only `mise run oracles` shows that a vector is what its oracle writes. A file in `Tests/Vectors/` with no oracle fails.

## The vectors

| File                                              | Oracle                                   | Lines | Each line                                                                                                                                                              |
| ------------------------------------------------- | ---------------------------------------- | ----- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Tests/Vectors/input-items.jsonl`                 | `Oracles/rust/input-items.rs`            | 311   | One byte stream fed to the Rust SDK's `input::Parser` in one way, and every item it returned                                                                           |
| `Tests/Vectors/reconciler-cases-rust.jsonl`       | `Oracles/rust/reconciler-cases.rs`       | 484   | One hand-built case of `Oracles/reconciler-cases.json` through the Rust SDK's `reconcile::Doc`: both views with the ids it derived (or its refusal) and the operations |
| `Tests/Vectors/reconciler-cases-typescript.jsonl` | `Oracles/typescript/reconciler-cases.ts` | 484   | The same cases through the TypeScript SDK's `View`                                                                                                                     |
| `Tests/Vectors/reconciler-pairs.jsonl`            | `Oracles/typescript/reconciler-pairs.ts` | 144   | `{"first": regions, "ops": [op…], "second": regions}`: the frame operations the TypeScript SDK's reconciler turns the first view into the second with                  |
| `Tests/Vectors/reconciler-rust-pairs.jsonl`       | `Oracles/rust/reconciler-pairs.rs`       | 144   | The same pair as in `reconciler-pairs.jsonl`, through the Rust SDK's `reconcile::Doc`, with the ids it derived                                                         |
| `Tests/Vectors/wire-chunks.jsonl`                 | `Oracles/rust/wire-chunks.rs`            | 2290  | One message body at one `apc` limit: the pieces the Rust SDK's `wire::chunks` cuts it into and the bytes its encoder writes                                            |

In the Rust oracles' files every field of bytes is written one way. A JSON string is the bytes as UTF-8 text; bytes that are not valid UTF-8 are an object `{"base64": …}` holding them as padded standard base64. Bytes that hold a run of at least 1024 bytes repeating a unit of at most 64 bytes are an array of `[bytes, repeat]` parts instead, each part's bytes a string or `{"base64": …}`, which make the bytes in order once each part's bytes are repeated that many times. A reader compares bytes, `Array(string.utf8)` in Swift, never strings: Swift's `==` on `String` takes a base letter followed by a combining mark and the precomposed letter as equal, which would hide a wrong cut.

### wire-chunks.jsonl

Each line is one body at one limit, its keys in this order:

- `case`: the name of the input, the same on every line of that input.
- `via`: `"encode"` when the line comes from `wire::encode(verb, params, body, limit, "k7")`, `"encoder"` when it comes from `wire::Encoder::encode(message)` (with the body, verb and parameters that message gives).
- `verb`: the message's verb (`b`, `f`, `o`, `q`, `s`, `x`).
- `params`: the message's parameters, an array of `[key, value]` pairs, as the encoder takes them.
- `body`: the message body, as bytes.
- `limit`: the `apc` limit in bytes.
- `chunk`: the chunk id given to `wire::encode` (`"k7"`), or null when an `Encoder` chose it.
- `earlier`: null for `wire::encode`; for an `Encoder`, how many messages it had chunked before this one, from which it numbers the next chunk id.
- `pieces`: what `wire::chunks(body, limit)` returned, each piece as bytes; an empty body gives no pieces.
- `encoded`: the bytes the encoder wrote, as bytes: one APC string when the body is within the limit, else one APC string per piece with `c=<chunk>` and `m=1` on every piece but the last.

The inputs are fixed in the oracle: bodies with `;k=v;`-shaped segments, 2-, 3- and 4-byte UTF-8 scalars, a combining sequence, emoji with joiners, bytes that are not UTF-8 and an empty body, given to `wire::encode`; one message of each kind the wire encodes (`hello` and `blobs` queries, an open, frames with every operation and with none, blobs with and without a MIME type and empty, a sheet and its removal, a close), given to a new `Encoder`; each at every limit from 0 to 64 and at `APC_LIMIT` (65536). The wire takes every limit and cuts at least one byte per piece, so limit 0 cuts as limit 1. The `limit-boundary` lines hold a body one byte under, at and one over each limit (the long bodies, pieces and encoded bytes written as repeated parts), the `encoder-sequence` lines one `Encoder` at limit 16 numbering 41 messages, every tenth short enough to take no chunk id, and the `encoder-set-limit` lines one `Encoder` whose limit `Encoder::set_limit` changes before each message. The SDK has no chunking test of its own; the input of its one example, the doctest of `wire::encode` (verb `o`, body `{"id":"s1"}`), is the case `sdk-encode-doc-example`, at every limit.

### input-items.jsonl

Each line is one stream fed one way, its keys in this order:

- `case`: the name of the stream, the same on every line of that stream.
- `input`: the stream, as bytes.
- `splits`: the offsets where one call to `Parser::feed` ends and the next begins; no splits means the stream is fed whole.
- `flushes`: the offsets after whose feed `Parser::flush` was called, each a split or the stream's length.
- `items`: every item the parser returned, in order. Each has a `type`, then the item's payload, then `at`, the number of the stream's bytes fed when it came out, and `by`, `"feed"` or `"flush"` for the call that returned it. `keys` and `osc5522` carry `bytes`, the item's bytes; `reply` and `event` carry `variant`, the name of the Rust enum's variant (`Hello`, `Blobs`, `Unknown`, `Ack`, `Action`…), and `raw`, the JSON body the parser decoded; `da1` carries nothing more.

Each stream is fed whole, split at every byte and cut in half, each with and without a flush at its end, and in the further splits the oracle names for it; a stream over a mebibyte is fed whole, cut around its terminator and fed a mebibyte at a time instead. The streams hold replies and events as APC and as OSC 877, ended by ST and by BEL, a Windows ConPTY's win32-input-mode keys and focus reports around them, DA1 answers, CSI with intermediate bytes, clipboard packets, a bracketed paste whose text looks like messages and one holding a second paste start, keys between messages, a lone ESC and ESC before a C0 byte, DEL, a UTF-8 lead byte and a letter, a cut APC, a cut OSC and a partial CSI each followed by more bytes with and without a flush between, an APC start and a paste start inside a message, parameters with an empty value, an empty key, a bad key and a value with a space, the two pieces of a chunked message (which the parser does not join), 8-bit C1 controls (plain bytes to the parser, so `0x9c` ends nothing), messages just within and just over the parser's size cap (`MAX_MESSAGE`, 32 MiB: APC ended by ST, OSC 877 ended by BEL and a clipboard packet, each followed by a message), and garbage. The streams of the SDK's own input tests, in `src/input.rs` and `tests/session.rs`, are the cases named `sdk-…`. The parser takes DA1 answers and clipboard packets out of the stream as items of their own, and the file records that as it is.

### reconciler-cases-rust.jsonl and reconciler-cases-typescript.jsonl

Each line is one case run through one SDK's reconciler, its keys in this order, the same in both files and in the same order of cases:

- `case`: the name of the case, the same in both files.
- `input`: `{"first": view, "second": view}`, the case's two views as the program parsed them from `Oracles/reconciler-cases.json`, so a numeric key shows as that SDK read it (the TypeScript program reads every number as a double, so `-0` is `0` and a number past 2^53 is rounded).
- `first`: the first view as the SDK built it, `{"main": node, "dock": node, "layer": node}` with a null for a region the view lacks and with `id` on every node, the id the SDK derived; or `{"refused": message}` when the SDK would not take the view, the message as the SDK gave it.
- `ops`: the operations that turn `first` into `second` at surface `s1`, the form of `reconciler-pairs.jsonl`; null when either view was refused.
- `second`: the second view, as `first`.

The two SDKs read the cases from one file, `Oracles/reconciler-cases.json`, an array of `{"case", "first", "second"}`, because a copy in each program could drift and the two vectors would then not be about the same inputs; the number of cases is the one `scripts/oracles.py` holds. The Rust SDK builds a view with `Doc::from_json` and turns it into the next with `Doc::ops`. The TypeScript SDK has no entry point that takes a whole view as JSON, so the program makes each node with `fromJson`, each region that is a list a list of such nodes, and gives the object of regions to `View.from`: what the TypeScript lines say about a view that is not an object of regions, or a node that is not well formed, is what those two calls say, not an entry point of the SDK's.

The cases cover: every kind either SDK treats as text (`text`, `md`, `code`, `ansi`, `math`, `doc`, `el`, `shimmer`, `input`, `editor`: a text that grew is an `append` of what it grew by, any other change a `replace`) and kinds that only look like one; texts that grow, shrink, change in place and change by a combining mark, a joiner, a CRLF or a variation selector; prop values of every JSON type changing into every other, integral floats, `-0`, numbers past 2^53, and prop names that are properties of a JavaScript object (`constructor`, `__proto__`…); keys that are strings, integers, floats, negative, past 2^53 and a string of digits beside a number; a duplicate key among siblings with every kind of character in it, so the refusal's message is held character by character; a region changing its root's kind, regions added and removed, an unknown region name, a region that is false, true, a list or a string, and a view that is not an object; keyed children reordered, moved between parents, changing kind, beside unkeyed ones; a node's own `id` beside the derived ones, equal to another node's derived id; empty views; and nodes that are not well formed (a `k` that is not a string, a `p` that is not an object, a `c` that is not a list).

The two SDKs agree on most cases and differ on the rest: how a view that is not an object of regions is read, a node that is not well formed, how a numeric key is written in an id and when two keys are one, whether props that differ only in how a number is written (`1` and `1.0`) differ, a prop named like a JavaScript object's own property, and how a character is written in a refusal's message. The lines hold both; a test of the Swift reconciler picks the SDK whose behavior the Swift one follows for each of those, and says so.

### reconciler-rust-pairs.jsonl

Each line is one pair of `reconciler-pairs.jsonl`, in its order, in the same form (`{"first": regions, "ops": [op…], "second": regions}`), run through the Rust SDK: `first` and `second` are the pair's views with the ids the TypeScript SDK derived removed, built with `Doc::from_json`, and written with the ids the Rust SDK derived; `ops` is what `Doc::ops` gives at surface `s1`. A line that differs from the same line of `reconciler-pairs.jsonl` shows a pair on which the SDKs derive other ids or give other operations. The oracle reads the pairs from the file the TypeScript oracle wrote in the same run (`reads` in `ORACLES`), so the two cannot be about different pairs.

The vectors sit outside every Swift target, so a test reads them from `Tests/Vectors/` by path.

## Adding an oracle

1. Write the program in `Oracles/<language>/`, calling the SDK of that language from the exported tree (its folder is an argument, then the number of lines) on fixed or seeded inputs, and writing the vector to standard output. Inputs two oracles share are one data file in `Oracles/` that both read (`reconciler-cases.json`), never a copy in each. A Rust program is a binary of `Oracles/rust/Cargo.toml` (its `[[bin]]` list), shares `Oracles/rust/common.rs` for its arguments and output, and calls only the crate's public API; a new dependency is added to `Cargo.toml`, and `Cargo.lock`, which pins every version, is written again with the pinned `cargo` in a copy of `Oracles/` beside an export of the pin.
2. Register it in `ORACLES` in `scripts/oracles.py` with the vector's file name, its runtime (`bun` or `rust`), the program (for Rust, the binary's name under `rust/`), the SDK folder it is given and its line count (and `reads`, the vector of an earlier oracle, when it works on that oracle's output of the same run: it is given that file's path last), and register a check of one line in `SHAPES` in `scripts/check-vectors.py`.
3. Run `mise run oracles -- --write`, read the diff, and commit the program and the vector together.

## Licence

The vectors are the output of the SDKs run on this repository's own inputs, not the SDKs' source. They hold no code of it; the few inputs taken from the SDK's own tests are short protocol messages (a `hello` reply, an `ack` event, a DA1 answer, a clipboard packet), so no notice of the SDK's MIT licence is committed. Anything that copies SDK source into this repository adds its notice to `THIRD_PARTY_NOTICES.md` first.
