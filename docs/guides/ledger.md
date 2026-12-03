---
type: guide
description: The ledger of the ports' tests, how a slice ports a test and marks it, when a test is not applicable, and how a new release of the SDKs shows up
---

# Ledger

Stencil's SDKs hold tests of their own, and this package's Swift code is held to them: every test of the ports is either a Swift test of this package or a line saying why it is not. `Tests/ledger.tsv` is the list, with one line for each port test, and `mise run ledger` is the check that no port test goes unlisted. The ledger is the other half of [the oracles](oracles.md): an oracle makes the SDK write what it returns, and the ledger makes each test the SDK holds a test of ours.

## The tests it lists

`scripts/ledger.py` reads the tests from an export of the commit `scripts/config/tern-sdk.json` pins, made as `scripts/oracles.py` makes it (the first run on a machine fetches the commit, and no later run needs the network).

| Port   | Tests listed                                                                   | Not listed                                                 |
| ------ | ------------------------------------------------------------------------------ | ---------------------------------------------------------- |
| Go     | every `Test…(t *testing.T)` function of `go/tern/session_regression_test.go`   | the other `_test.go` files, among them the examples' tests |
| Python | every `test…` function of `python/tests/test_regressions.py`                   | the other files of `python/tests/`                         |
| Rust   | every `#[test]` function of `rust/src/**/*.rs`, and of `rust/tests/session.rs` | the tests inside `rust/examples/`                          |

The Rust SDK's tests are listed whole. Of the Python and Go SDKs only the regression file is, which the Python file's docstring calls contract regressions exercised through scripted input and failing I/O: the SDKs' other tests hold what each port does for its own language.

## The ledger

`Tests/ledger.tsv` is tab separated, with a header and one line for each test, sorted by port, file, then name. A line is a row of a table a person reads with `column -t -s "$(printf '\t')"` and diffs line by line, and no test's name holds a tab; a JSON Lines file would diff as well but not read as a table.

| Column | Holds                                                                                       |
| ------ | ------------------------------------------------------------------------------------------- |
| port   | `go`, `python` or `rust`                                                                    |
| file   | the file of the SDK that holds the test, from the SDK's root                                |
| test   | the test's name                                                                             |
| slice  | the step of the SDK's plan that ports it                                                    |
| status | `pending`, `ported` or `not applicable`                                                     |
| note   | empty when `pending`, the Swift test's name when `ported`, the reason when `not applicable` |

Every line starts `pending`. A Rust test's slice comes from its file, by the table `RUST_SLICES` in `scripts/ledger.py`.

| File                                                         | Slice |
| ------------------------------------------------------------ | ----- |
| `rust/src/input.rs`, `rust/src/wire.rs`                      | 4     |
| `rust/src/reconcile.rs`                                      | 5     |
| `rust/src/session.rs`, `rust/tests/session.rs`               | 6     |
| `rust/src/ui/`                                               | 9     |
| `rust/src/keys.rs`, `rust/src/record.rs`, `rust/src/term.rs` | 10    |
| `rust/src/helpers.rs`, `rust/src/plain.rs`                   | 11    |

A Python or Go regression test has the slice of the layer its body exercises, which only the body tells (the file holds tests of the session, the keys and the terminal together). When a body exercises two layers the test takes the later slice, because it needs both.

## Porting a test

The slice that ports a test writes the Swift test and changes the test's line, in the same commit:

1. Write the Swift test in `Tests/`, named as the package names tests: backticked, in sentence form, declared as ``func `name`()`` after `@Test` (with arguments, if it has some).
2. Change the line's status to `ported` and its note to the Swift test's name, exactly as written between the backticks, with no backticks of the note's own.
3. Run `mise run ledger`. A name that no file of `Tests/` declares fails, so a renamed or deleted Swift test shows up in the line that names it.

One Swift test may be the note of several lines, as when two ports hold the same test, and a port test one Swift test only partly covers waits for a second Swift test; the ledger names one test for each line.

A slice is closed when `mise run ledger -- --through N` passes, with N its number: it fails while any line of a slice up to N is `pending`, naming each. The ledger run without it passes with pending lines, so the gate can run it from the first slice.

## Not applicable

`not applicable` is right when a port test holds the port to something this package does differently by design, and the plan that makes the difference says so under its Decisions. A test of a language's own mechanism (a Python signal handler, a Go context) is the likely case. The note says what the difference is, in at least three words; a test that is merely hard to port, or whose subject the package has not reached yet, stays `pending`.

## The check

`mise run ledger` first runs the script's own tests (`scripts/test-ledger.py`, on a made-up export and ledger in a temporary folder, one case for each rule below), then reads the real ones and fails, naming each offender, when:

- a `ported` line names a test that no file under `Tests/` declares
- a line names a test the port does not have
- a line's slice is not the table's, for a Rust file, or is `?` or none of 4, 5, 6, 9, 10 and 11, for another port
- a line's status is none of the three, a `pending` line has a note, or a `not applicable` line has a reason of fewer than three words
- a line is out of order or listed twice
- a port's test has no line

Every run prints the counts by port, slice and status. `mise run check` runs it, and `mise run ledger -- --through N` is how a slice is closed.

## A new release of the SDKs

A new release is a new commit in `scripts/config/tern-sdk.json`. After it moves, `mise run ledger` fails naming each new test (no line) and each test that went (a line the port does not have). `mise run ledger -- --sync` adds a `pending` line for each new test, with its file's slice for a Rust test and `?` for another port's, which the check fails until someone reads the test's body and sets the slice. A line of a test that went is removed by hand, after reading what its status was: a `ported` line of a deleted test leaves a Swift test the SDK no longer holds to account.
