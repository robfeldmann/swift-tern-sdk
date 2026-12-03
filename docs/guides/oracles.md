---
type: guide
description: The oracles that write the vector files the tests are held to, the pinned Stencil SDKs they call, and how to run, add or check one
---

# Oracles

An oracle is a small program that calls Stencil's own SDK on fixed inputs and writes what the SDK returns as a vector file. The Swift tests are held to those files, so a test never agrees only with what the same agent thought of. A vector is written by its oracle and never edited by hand: when it must change, the oracle or the pinned SDK changes and `mise run oracles -- --write` writes it again, so the change shows as a diff.

## The pin

`scripts/config/tern-sdk.json` names the SDKs' repository (<https://github.com/stencil-hq/tern-sdk>, MIT, folders `go`, `python`, `rust` and `typescript`) and the full hash of the commit this package follows. `scripts/oracles.py` fetches exactly that commit into `.tools/tern-sdk/<commit>.git/`, which Git ignores, and checks that the store holds it. The store is a bare repository, an object store with no work tree, so there is no checkout whose files could be edited, shadowed or hidden from Git.

Each run exports the pinned commit's tree into a temporary folder, copies `Oracles/` beside it, and runs every oracle there: its working folder and its `HOME` are folders of the run, and its environment is `PATH`, `HOME`, `LANG` and `TZ=UTC` and nothing else. A `BUN_OPTIONS` variable, a `bunfig.toml` at the repository's root or a git configuration therefore cannot change a vector. The temporary folder goes when the run ends.

Bun is pinned in `mise.toml` (`mise.lock` records it), and `scripts/oracles.py` refuses another version when an oracle runs with Bun, so the vectors do not move with the host's Bun. Rust is not pinned yet: the first oracle that needs it pins the toolchain beside that oracle, at the edition the SDK's `rust` folder asks for (2024).

An oracle's installs and builds go in the run's own folder, never in the store. A Rust oracle commits its own `Cargo.lock` and builds with `--locked` and a target folder outside the exported tree, because the SDK's `rust` folder tracks no lock file and its dependencies are caret ranges. Such a build fetches crates, so it needs the network on every run, not only the first.

The TypeScript oracles import the SDK's source only and need none of its packages, so they install nothing. Their only use of the network is the first fetch.

## Tasks

| Task                          | What it does                                                                                                     |
| ----------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| `mise run check`              | Runs `oracles` with the tests, then every check, among them `scripts/check-vectors.py`                           |
| `mise run oracles`            | Fetches the pin if absent, runs every oracle in a temporary folder, and compares each file with `Tests/Vectors/` |
| `mise run oracles -- --write` | Replaces the committed vectors with what the oracles write                                                       |

`oracles` exits 0 when every file is identical and no file of `Tests/Vectors/` lacks an oracle. It exits 1 naming the file and its first differing line, a committed file that is missing, or a file no oracle writes (`--write` reports that file too), and 2 when the harness cannot run: a pin that names a commit the repository does not have, a failed fetch, another Bun.

The gate runs `oracles`, so a fresh checkout needs the network once, for the first fetch. The alternative is a gate step that runs only when the store already exists and says so when it skips; it would never need the network, and it would also never catch a vector that drifted on a machine that has not fetched.

CI runs `mise run oracles` in the lint job, after the checks, and fetches the pin there on every run. CI has not run on GitHub yet, so that step is unproven ([Toolchains and CI](toolchains-and-ci.md)).

`scripts/check-vectors.py` needs neither the SDK nor Bun and runs in every `hk` check, so in the lint job too. It checks only that each file an oracle writes is well formed: it ends in a newline, has the number of lines the oracle is given, and each line is compact JSON of the shape the oracle writes. It cannot tell a vector edited by hand to another well formed value from one an oracle wrote; only `mise run oracles` shows that a vector is what its oracle writes. A file in `Tests/Vectors/` with no oracle fails.

## The vectors

| File                                   | Oracle                                   | Lines | Each line                                                                                                                                             |
| -------------------------------------- | ---------------------------------------- | ----- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Tests/Vectors/reconciler-pairs.jsonl` | `Oracles/typescript/reconciler-pairs.ts` | 144   | `{"first": regions, "ops": [op…], "second": regions}`: the frame operations the TypeScript SDK's reconciler turns the first view into the second with |

The vectors sit outside every Swift target, so a test reads them from `Tests/Vectors/` by path.

## Adding an oracle

1. Write the program in `Oracles/<language>/`, calling the SDK of that language from the exported tree (its folder is an argument, then the number of lines) on fixed or seeded inputs, and writing the vector to standard output.
2. Register it in `ORACLES` in `scripts/oracles.py` with the vector's file name, its runtime, the program, the SDK folder it is given and its line count, and register a check of one line in `SHAPES` in `scripts/check-vectors.py`.
3. Run `mise run oracles -- --write`, read the diff, and commit the program and the vector together.

## Licence

The pairs are the output of the SDK run on this repository's own seeded inputs, not the SDK's source, and hold no text of it, so no notice of the SDK's MIT licence is committed. Anything that copies SDK source into this repository adds its notice to `THIRD_PARTY_NOTICES.md` first.
