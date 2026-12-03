---
type: guide
description: Where TernWire and its tests came from in swift-tsp, the differences from the originals that are allowed, and how to compare the copy with swift-tsp
---

# Where the wire came from

`TernWire` and `Tests/TernWireTests/` are copies of the wire of swift-tsp, a Swift package for the same protocol: its `Sources/TSPWire/` and `Tests/TSPWireTests/`. Each type keeps its name (`TSPProtocol` among them); only the module's name changes, from `TSPWire` to `TernWire`.

`scripts/config/wire-origin.json` is the one list of how the copy may differ from its original:

| Key       | Holds                                                                                     |
| --------- | ----------------------------------------------------------------------------------------- |
| `commit`  | the swift-tsp commit the copy was made from                                               |
| `renames` | the names replaced in an original's text before it is compared (`TSPWire` to `TernWire`)  |
| `folders` | each original folder, the folder that copies it, and the subfolders left out (`Fixtures`) |
| `files`   | for a file, its allowed `hunks`, or in `notMoved` the reason it has no copy               |
| `added`   | a file of the copy that has no original, with its reason                                  |

A hunk lists the original's lines, after the renames, and the lines the copy has in their place, with the reason. There are three kinds of difference:

- `ProgramStreamDecoder` has no `Equatable` conformance below Swift 6.4, so its conformance is an extension behind `#if compiler(>=6.4)`.
- `JSONTestSuiteTests` reads the names of its cases from the folder, since `Bundle.urls(forResourcesWithExtension:)` gives `[NSURL]` on Linux.
- A test that reads a recording of omp, or the corpus of them that `TSP_CORPUS` names, stays in swift-tsp. This package holds only the JSON test suite and recordings of the elements program, so `Recording.swift`, `RecordingTests.swift` and `StreamRecordingTests.swift` differ from their originals where those tests were, and a test of `RecordingTests` reads an elements recording where the original read one of omp's.

## Comparing

``` sh
mise run wire:compare -- --source <a swift-tsp work tree or git directory> [--rev <commit>]
```

The task reads the original from the commit with `git show`, never from a working tree's files, so a checkout with edits in progress does not matter. `--rev` defaults to the commit the list names; another commit shows what swift-tsp has changed since. It prints one line for each file under `Sources/TernWire/` and `Tests/TernWireTests/` (the fixtures are left out):

| Line          | Meaning                                                                                                                                                                   |
| ------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `same`        | the copy is its original                                                                                                                                                  |
| `names alone` | only the renames differ                                                                                                                                                   |
| `allowed`     | the copy differs in hunks the list names, and in no other                                                                                                                 |
| `differs`     | the copy differs beyond the list, or the list is stale (a hunk no longer applies, a listed file is gone); a unified diff of the renamed original against the copy follows |
| `not moved`   | an original with no copy, and the reason the list gives                                                                                                                   |
| `missing`     | an original with no copy that the list does not name                                                                                                                      |

The last line counts each. The exit status is 0 when every file is `same`, `names alone`, `allowed` or `not moved`, 1 otherwise, and 2 for a wrong call: a source that is no git repository, a commit it lacks, a list that is malformed.

When swift-tsp changes the wire, copy the changed files, rename them, run the comparison, and list in the file only a difference that is meant to stay. Set `commit` to the new swift-tsp commit once the comparison passes at it. The comparison is not part of the gate, which needs no other repository; `mise run wire:test`, which the gate runs, checks `scripts/compare-wire.py` on a made-up repository.
