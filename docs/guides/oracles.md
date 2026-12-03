---
type: guide
description: The oracles that write the vector files the tests are held to, the pinned Stencil SDKs they call, and how to run, add or check one
---

# Oracles

An oracle is a small program that calls Stencil's own SDK on fixed inputs and writes what the SDK returns as a vector file. The Swift tests are held to those files, so a test never agrees only with what the same agent thought of. A vector is written by its oracle and never edited by hand: when it must change, the oracle or the pinned SDK changes and `mise run oracles -- --write` writes it again, so the change shows as a diff.

## The pin

`scripts/config/tern-sdk.json` names the SDKs' repository (<https://github.com/stencil-hq/tern-sdk>, MIT, folders `go`, `python`, `rust` and `typescript`) and the full hash of the commit this package follows. `scripts/oracles.py` fetches exactly that commit into `.tools/tern-sdk/<commit>/`, which Git ignores, and checks that its `HEAD` is the pinned commit with no tracked file changed. It never moves a checkout afterwards: a checkout that differs from the pin is an error, and removing the folder fetches it again. The fetch is the only use of the network, and it happens once.

The TypeScript oracles import the SDK's source only and need none of its packages, so nothing is installed in the checkout. An oracle that needs an install does it inside that folder.

Bun is pinned in `mise.toml` (`mise.lock` records it), and `scripts/oracles.py` refuses another version, so the vectors do not move with the host's Bun. Rust is not pinned yet: the first oracle that needs it pins the toolchain beside that oracle, at the edition the SDK's `rust` folder asks for (2024).

## Tasks

| Task                          | What it does                                                                                                       |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| `mise run oracles`            | Fetches the pin if absent, runs every oracle into a temporary folder, and compares each file with `Tests/Vectors/` |
| `mise run oracles -- --write` | Replaces the committed vectors with what the oracles write                                                         |
| `mise run check`              | Runs `oracles` with the tests, then every check, among them `scripts/check-vectors.py`                             |

`oracles` exits 0 when every file is identical. It exits 1 naming the file and its first differing line (and a committed file no oracle writes), and 2 when the harness cannot run: a pin that names a commit the repository does not have, a failed fetch, a checkout that is not the pin, another Bun.

The gate runs `oracles`, so a fresh checkout needs the network once, for the first fetch. The alternative is a gate step that runs only when `.tools/tern-sdk/<commit>/` already exists and says so when it skips; it would never need the network, and it would also never catch a vector that drifted on a machine or in a CI job that has not fetched.

`scripts/check-vectors.py` needs neither the SDK nor Bun and runs in every `hk` check: each line of a vector file parses, has the shape its oracle writes, is the compact JSON the oracle writes, and the file has the number of lines the oracle writes. A file in `Tests/Vectors/` with no registered oracle fails.

## The vectors

| File                                   | Oracle                                   | Lines | Each line                                                                                                                                             |
| -------------------------------------- | ---------------------------------------- | ----- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Tests/Vectors/reconciler-pairs.jsonl` | `Oracles/typescript/reconciler-pairs.ts` | 144   | `{"first": regions, "ops": [op…], "second": regions}`: the frame operations the TypeScript SDK's reconciler turns the first view into the second with |

The vectors sit outside every Swift target, so a test reads them from `Tests/Vectors/` by path.

## Adding an oracle

1. Write the program in `Oracles/<language>/`, calling the SDK of that language from the pinned checkout (its path is an argument) on fixed or seeded inputs, and writing the vector to standard output.
2. Register it in `oracles()` in `scripts/oracles.py` with the vector's file name, and in `FILES` in `scripts/check-vectors.py` with the line count and a check of one line.
3. Run `mise run oracles -- --write`, read the diff, and commit the program and the vector together.

## Licence

The pairs are the output of the SDK run on this repository's own seeded inputs, not the SDK's source, and hold no text of it, so no notice of the SDK's MIT licence is committed. Anything that copies SDK source into this repository adds its notice to `THIRD_PARTY_NOTICES.md` first.
