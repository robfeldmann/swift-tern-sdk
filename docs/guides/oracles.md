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

| File                                                 | Oracle                                      | Lines | Each line                                                                                                                                                |
| ---------------------------------------------------- | ------------------------------------------- | ----- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Tests/Vectors/input-items.jsonl`                    | `Oracles/rust/input-items.rs`               | 311   | One byte stream fed to the Rust SDK's `input::Parser` in one way, and every item it returned                                                             |
| `Tests/Vectors/reconciler-pairs.jsonl`               | `Oracles/typescript/reconciler-pairs.ts`    | 144   | `{"first": regions, "ops": [op…], "second": regions}`: the frame operations the TypeScript SDK's reconciler turns the first view into the second with    |
| `Tests/Vectors/session-transcripts-rust.jsonl`       | `Oracles/rust/session-transcripts.rs`       | 37    | One script of `Oracles/session-scripts.json` played against the Rust SDK's `Session`: each step, and what the session wrote, sent and handed the program |
| `Tests/Vectors/session-transcripts-typescript.jsonl` | `Oracles/typescript/session-transcripts.ts` | 37    | The same script played against the TypeScript SDK's `Session`, in the same form                                                                          |
| `Tests/Vectors/wire-chunks.jsonl`                    | `Oracles/rust/wire-chunks.rs`               | 2290  | One message body at one `apc` limit: the pieces the Rust SDK's `wire::chunks` cuts it into and the bytes its encoder writes                              |

In the Rust oracles' files and in both session transcripts every field of bytes is written one way. A JSON string is the bytes as UTF-8 text; bytes that are not valid UTF-8 are an object `{"base64": …}` holding them as padded standard base64. Bytes that hold a run of at least 1024 bytes repeating a unit of at most 64 bytes are an array of `[bytes, repeat]` parts instead, each part's bytes a string or `{"base64": …}`, which make the bytes in order once each part's bytes are repeated that many times. A reader compares bytes, `Array(string.utf8)` in Swift, never strings: Swift's `==` on `String` takes a base letter followed by a combining mark and the precomposed letter as equal, which would hide a wrong cut.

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

### session-transcripts-rust.jsonl and session-transcripts-typescript.jsonl

Both files play the 37 scripts of `Oracles/session-scripts.json`, in its order, one script per line: `session-transcripts-rust.jsonl` against the Rust SDK's `Session` (made with `Session::with_terminal` over a terminal of the oracle's own), `session-transcripts-typescript.jsonl` against the TypeScript SDK's `Session` (made with `connect` over an input and an output of the oracle's own). A session that does no input or output replays a line on its own: the line holds every byte the terminal sends, so the scripts file is only the oracles' input.

A line has the keys `script`, the script's name, and `steps`, its steps in order. Each entry of `steps` has these keys in this order:

- `step`: the step, one of three things. A call the program makes is an object whose first key is `call`, the call's name, followed by its arguments (the calls are listed below). Bytes the terminal sends are `{"input": bytes}`. A wait running out is `{"wait": "hello"}`, the session's wait for a `hello` reply, which follows the `start` it belongs to, or `{"wait": "keys"}`, the program calling `next` and getting nothing more once the session has decided that a lone ESC is a key of its own.
- `result`: what a call returned, on the step that was current when it returned. Most calls return at once, on their own step. `start` and `blobs` wait for the terminal: they read the input steps that follow them, one step per read, and their result lands on the last input step they read, or on the `wait` after it when the wait runs out; their own step then has `null`, and the script goes on at the first input step the call did not read. A result is `null` for a call that returns nothing, `{"error": name}` for a call that failed (the Rust `Error` variant, such as `"SurfaceClosed"`, or the TypeScript error's `"Name: message"`), and `{"missing": true}` for a call the TypeScript `Session` does not have. Steps that are not calls have `null`.
- `terminal`: what the session did to its terminal during the step, in order: `{"write": bytes}` for each write, as the session cut it; for Rust, `{"modes": [paste, kitty]}` when it set bracketed paste and the kitty keyboard on or off and `{"restore": true}` when it gave the terminal back; for TypeScript, `{"raw": mode}` when it set the input's raw mode. This is where to read how the session cut its writes and chunked a body.
- `sent`: the step's writes joined and read as TSP, in order. Each APC string `ESC _ tsp;<verb>;<key>=<value>;…;<body> ESC \` is `{"verb", "params", "body"}`: the verb, the parameters as `[key, value]` pairs of strings, and the body as JSON, except a blob's (`b`), which is its base64 text as a string. The pieces of a chunked message (each with `c=<chunk>`, all but the last with `m=1`) are one entry, their bodies joined, with the parameters of the first piece but `c` and `m`. Bytes outside a message, such as the DA1 query `ESC [ c` and the input modes, are `{"raw": bytes}`, one entry for each run between messages. A Swift session's messages are compared with this.
- `received`: what the session handed the program during the step, in order: `{"key": key}`, the SDK's key as its JSON (Rust leaves out the modifiers that are false, TypeScript writes all four); `{"event": event}` for an event no handler took; `{"msg": message, "event": event}` for one a node's handler turned into a message; and, for Rust only, `{"clipboard": bytes}` for an OSC 5522 packet. An event is the JSON body the terminal sent.

The calls and their arguments:

- `blob`: offers `data` (its UTF-8 bytes) with an optional `mime`, and returns the blob's id.
- `blobs`: asks the terminal which of `ids` it has, and returns those.
- `caps`: returns the capabilities, `{"term", "version", "kinds", "features", "apc", "credits", "cols", "cell", "dark", "reduceMotion", "hour12"}`, `cols` and `cell` null when the session has none.
- `close`: ends the session; every script ends with it, or with a `start` that returned `false`.
- `closeSurface`: closes the surface, with `keep`.
- `focus` (`id`, or none to clear it), `reveal` (`id`, and `at`: `start`, `end` or `nearest`), `scroll` (`id`, and `by`: `line-up`, `line-down`, `page-up`, `page-down`, `start` or `end`), `settle` (`id`), `suspend` and `resume`: the surface's operations.
- `open`: opens a surface with the options in `surface`: `id`, `mode` (`inline`, `screen` or `flow`), `title`, `role`, `listen`, `adopt`, `keep`, `closable`, `chat` and `font` (`mono` or `sans`). It returns the surface's id. Later calls name a surface by `surface`, its index among the surfaces the script's `open` calls returned.
- `raw`: writes `bytes` as they are.
- `render`: renders `view`, an object with the regions `main`, `dock` and `layer`, each one node or an array of nodes. A node is a wire node without its id (`k`, `p`, `c`) and an `on` object from a trigger to the message its handler hands the program: `click`, `menu:<action>`, `hold:<action>` and `action:<action>` hand the message as it is, `select` hands `<message>:<item>`, `toggle` `<message>:<collapsed>` and `change` `<message>:<value as JSON>`.
- `send`: sends `ops`, frame operations in their wire form (`text`, `set`, `splice`, `del`).
- `start`: makes the session, with `app`, `version`, `features` and, when given, `bracketedPaste` and `kittyKeyboard`; it returns `true` once a `hello` reply came and `false` when the terminal is not Tern (a DA1 answer came first, or the wait ran out).
- `stylesheet`: sets the sheet `name` to `css`, or removes it when `css` is absent.

The scripts cover the handshake answered, answered by DA1 alone, by nothing, by DA1 before `hello`, in OSC 877 ended by BEL and by ST, in two pieces, followed in the same input by a key, a paste and an event, with bracketed paste and the kitty keyboard off and on, and by a `hello` with only its required fields and by one with every field; capabilities changed by `resize`, `theme`, `motion` and `features`; surfaces opened in each mode with each option, adopted, adopted when the terminal does not know them, and opened again under an id already open or closed; renders with credits withheld and granted, with one credit, unchanged, and acknowledged for an unknown surface, ahead of the sequence and behind it; a surface that does not listen; stylesheets set, changed, emptied and removed; every operation, alone and while the surface waits for credits, and raw bytes; `gone` for a surface and for nodes, with calls after it and after closing a surface; blobs offered, asked for, sent and already held, with input arriving while `blobs` waits; bodies, blobs and stylesheets over the `apc` limit, chunked; events routed to their surface and node through each kind of handler, to a second surface, to an unknown surface and to none, an `error`, a `visible` and an unknown event; a view with two children of one key; close with surfaces open, with a frame waiting and with a surface already gone, and close with none; keys, a lone ESC and a sequence cut across steps; clipboard packets; and replies the session did not ask for, among them a second `hello`.

Nothing in a run waits on a clock but three of the SDKs' own timers, and each wait is far longer than its timer: the `hello` wait of the one script that lets it run out (20 ms), a `keys` wait (100 ms against the sessions' wait for the rest of an escape sequence), and the TypeScript session's 50 ms drain at `close`. The Rust terminal hands the session one input step per read and answers a read that finds none with no bytes, so a call that waits for the terminal reads exactly the steps after it. The TypeScript oracle sends an input step, then lets the event loop turn once, which settles every promise the step started, before it goes on. The TypeScript file takes about two seconds of a run, almost all of it those drains.

Where the two files differ, the ports differ. The TypeScript session counts a surface opened with an id of its own when it names the next one; has no `keep` for a surface it opens, and no `raw` call; ignores calls on a surface that is gone or closed where Rust returns `SurfaceClosed`; takes an acknowledgement ahead of its sequence as its sequence where Rust takes it as given; sends an empty stylesheet as a removal; takes a second `hello` as new capabilities; fills `kinds` with every kind when `hello` leaves it out; writes the `hello` query and DA1 as two writes; and drops clipboard packets. A surface opened twice under one id is one surface to it and two to Rust, which closes both.

The vectors sit outside every Swift target, so a test reads them from `Tests/Vectors/` by path.

## Adding an oracle

1. Write the program in `Oracles/<language>/`, calling the SDK of that language from the exported tree (its folder is an argument, then the number of lines) on fixed or seeded inputs, and writing the vector to standard output. A Rust program is a binary of `Oracles/rust/Cargo.toml` (its `[[bin]]` list), shares `Oracles/rust/common.rs` for its arguments and output, and calls only the crate's public API; a new dependency is added to `Cargo.toml`, and `Cargo.lock`, which pins every version, is written again with the pinned `cargo` in a copy of `Oracles/` beside an export of the pin.
2. Register it in `ORACLES` in `scripts/oracles.py` with the vector's file name, its runtime (`bun` or `rust`), the program (for Rust, the binary's name under `rust/`), the SDK folder it is given and its line count, and register a check of one line in `SHAPES` in `scripts/check-vectors.py`.
3. Run `mise run oracles -- --write`, read the diff, and commit the program and the vector together.

## Licence

The vectors are the output of the SDKs run on this repository's own inputs, not the SDKs' source. They hold no code of it; the few inputs taken from the SDK's own tests are short protocol messages (a `hello` reply, an `ack` event, a DA1 answer, a clipboard packet), so no notice of the SDK's MIT licence is committed. Anything that copies SDK source into this repository adds its notice to `THIRD_PARTY_NOTICES.md` first.
