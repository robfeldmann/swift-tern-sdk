---
type: guide
description: Where TernWire and its tests came from in swift-tsp, the differences from the originals that are allowed, and how to compare the copy with swift-tsp
---

# Where the wire came from

`TernWire` and `Tests/TernWireTests/` began as copies of the wire of swift-tsp, a Swift package for the same protocol: its `Sources/TSPWire/` and `Tests/TSPWireTests/`, as they were at the commit the list below names. swift-tsp has held no wire since; it depends on this package's. swift-tsp is the author's own package and is not published, so its code is his and is MIT here, and `mise run wire:compare` needs a checkout of it that a reader outside the project does not have. Each type keeps its name (`TSPProtocol` among them); only the module's name changed, from `TSPWire` to `TernWire`.

`scripts/config/wire-origin.json` is the one list of how the copy may differ from its original:

| Key             | Holds                                                                                                                                            |
| --------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| `commit`        | the swift-tsp commit the copy was made from                                                                                                      |
| `renames`       | the names replaced in a `.swift` original's text before it is compared (`TSPWire` to `TernWire`)                                                 |
| `folders`       | each original folder, the folder that copies it, and in `skip` the subfolders left out, each with its reason                                     |
| `files`         | for a file, its allowed `hunks` (`.swift` files only), or in `notMoved` the reason it has no copy, or in `own` why its copy is the package's own |
| `notMovedUnder` | a glob over originals that have no copy, and the one reason for all of them                                                                      |
| `added`         | a file of the copy that has no original, with its reason                                                                                         |

A hunk lists the original's lines, after the renames, and the lines the copy has in their place, with the reason. A hunk that only inserts lines has no original lines and says where it goes: `after` holds the original's line before it (the inserted lines slid up as far as they go), or `atStart` is true for the start of the file; the same lines anywhere else differ. There are eight kinds of difference:

- `ProgramStreamDecoder` has no `Equatable` conformance below Swift 6.4, so its conformance is an extension behind `#if compiler(>=6.4)`.
- `ProgramStreamDecoder`'s `Head`, a message's verb and parameters, is internal where the original's is private, and its comment names OSC 877's introducer too: `TerminalStreamDecoder` reads the heads of a terminal's messages with it.
- `JSONTestSuiteTests` reads the names of its cases from the folder, since `Bundle.urls(forResourcesWithExtension:)` gives `[NSURL]` on Linux.
- A test that reads a recording of omp, or the corpus of them that `TSP_CORPUS` names, stays in swift-tsp. This package holds only the JSON test suite and recordings of the elements program, so `Recording.swift`, `RecordingTests.swift` and `StreamRecordingTests.swift` differ from their originals where those tests were, and a test of `RecordingTests` reads an elements recording where the original read one of omp's.
- `Node` compares children that share storage as equal and the rest in order, by recursion for its first levels and on a stack below them, where the original's synthesized equality recursed through every level and overflowed a 128 KiB thread stack on Windows at `JSONValue.nestingLimit`; `JSONCoding.swift`'s comment on the limit says so, and `JSONValueTests`' deep-body test runs in an exit test, so an overflow fails it rather than ending the run.
- `Event(json:)` keeps a known event whose fields do not fit it as `.other`, holding the object as it arrived, where the original threw the typed decoder's error: a missing field as the TypeScript SDK keeps an event raw, a field of the wrong type as the Rust SDK does (which fills in a default for a missing one); the doc comments of `Event` and its `other` case say so, and two tests of `DocumentShapesTests` and `GrowthTests` expect `.other` where the original expected an error.
- `Reply(json:)` keeps a `blobs` or `hello` reply whose fields do not fit it (a field of the wrong type, or a `blobs` reply without `have`) as `.other`, holding the object as it arrived, as the Rust SDK keeps a reply with a field of the wrong type, and `HelloReply` holds `version`, `terminal` and `kinds` as optionals, so a reply that lacks one is the reply and writes back without it (the Rust SDK fills in a default), where the original threw; `FieldReader` gains `optionalArray` for it, and the doc comments of `Reply` and `HelloReply` say so. A `cell` that does not fit costs only the `cell` in a `hello` reply and in a `resize` event: the message stays typed, `cell` is nil and the `cell` stays in `otherFields`, read with `FieldReader.tolerant`.
- `ResizeEvent` and `VisibleEvent` hold `surface` as an optional, written back absent when absent, since omp's wire types, the Rust SDK and the TypeScript SDK read `sf` as optional on those two events; every other event still requires it.

The fixtures are compared too. The JSON test suite and the elements program's recordings are the originals' bytes; omp's recordings, the examples' recordings and `gallery/` are not held here (`notMovedUnder`, with one reason each); `Fixtures/README.md` describes only the recordings held here, so it is `own`. A `skip` may only name a folder with no `.swift` file on either side.

The files with no original are listed in `added`, each with its reason. Seven are sources, the program's half of the wire and the hash of a blob's id: `Base64Pieces`, `ProgramMessageChunker` and `ProgramMessageEncoder`, which write a program's message as the strings it sends under the terminal's `apc` limit; `TerminalStreamDecoder`, which splits what a terminal writes into its messages and the bytes between; and `SHA256Hasher` over `CryptoKitSHA256` and `SwiftSHA256`, since the original takes a blob's id from CryptoKit in its terminal target. Thirteen are test files: `EncodedMessages` (what the encoding tests share), `EventDecodingPortTests`, `PythonPortTests` and `WireEncodingPortTests` (ports of the Rust, Python and Go SDKs' tests, each named in `Tests/ledger.tsv`), `EventFitTests` and `HelloReplyFitTests` (an event or reply whose fields do not fit), `ImportBoundaryTests` (`TernWire` imports nothing but CryptoKit, in one file and inside `#if canImport(CryptoKit)`), `InputItemsVectorTests` and `TerminalStreamDecoderTests` (the terminal's stream), `NodeEqualityTests` (`Node`'s hand-written equality), `ProgramMessageEncodingTests` (the encoder and its chunks), and `SHA256BackendTests` and `SHA256Tests` (both implementations of the hash).

## Comparing

``` sh
mise run wire:compare -- --source <a swift-tsp work tree or git directory> [--rev <commit>]
```

The task reads the original from the commit with `git show`, never from a working tree's files, so a checkout with edits in progress does not matter, and `--source` may be any folder of the repository. `--rev` defaults to the commit the list names; another commit shows what swift-tsp has changed since. It prints one line for each file under `Sources/TernWire/` and `Tests/TernWireTests/`, fixtures included. Only `.swift` files are read as text (UTF-8); every other file is compared as bytes, with no rename. A copy whose line endings were converted is a difference. A symbolic link anywhere in a copy, to a file or to a folder, is a difference too, since SwiftPM builds what it points at. A file named `.DS_Store` is ignored and no other.

| Line          | Meaning                                                                                                                                                                                                                                    |
| ------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `same`        | the copy is its original                                                                                                                                                                                                                   |
| `names alone` | only the renames differ                                                                                                                                                                                                                    |
| `allowed`     | the copy differs in hunks the list names and in no other, or the list says why it is the package's own (`own: <reason>`) or has no original (`added: <reason>`)                                                                            |
| `differs`     | the copy differs beyond the list, is a symbolic link, or the list is stale (a hunk or a `notMovedUnder` pattern no longer applies, a listed file is gone); a unified diff of the renamed original against the copy follows a `.swift` file |
| `not moved`   | an original with no copy, and the reason the list gives                                                                                                                                                                                    |
| `missing`     | an original with no copy that the list does not name                                                                                                                                                                                       |
| `skipped`     | a folder the list leaves out, with the number of originals and copies in it; not counted as a file                                                                                                                                         |

The line that starts `wire:compare:` counts each status of the files; with a `--rev` other than the list's, a line after it names both commits. The exit status is 0 when every file is `same`, `names alone`, `allowed` or `not moved`, 1 otherwise, and 2 for a wrong call: a source that is no git repository, a commit it lacks, a list that is malformed or whose `skip` hides a Swift file, a file that cannot be read or is not UTF-8.

The wire is changed here, never in swift-tsp: a file added here is listed in `added`, and a change to a file that was copied is listed as a hunk, each with its reason, so the comparison keeps saying how the wire has grown from what was copied. The comparison is not part of the gate, which needs no other repository; `mise run wire:test`, which the gate runs, checks `scripts/compare-wire.py` on a made-up repository.
