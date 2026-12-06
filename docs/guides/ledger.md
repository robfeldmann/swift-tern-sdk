---
type: guide
description: The ledger of the ports' tests, the slices that port them, how a test is marked ported or not applicable, what the check refuses, and how a new release of the SDKs shows up
---

# Ledger

Stencil's SDKs hold tests of their own, and this package's Swift code is held to them: every test of every port is either a Swift test of this package that runs or a line saying why it is not. `Tests/ledger.tsv` is the list, with one line for each port test, and `mise run ledger` is the check that no port test goes unlisted. The ledger is the other half of [the oracles](oracles.md): an oracle makes the SDK write what it returns, and the ledger makes each test the SDK holds a test of ours. The files left out of a list would hold the protocol's regressions, so no file is left out.

## The tests it lists

`scripts/ledger.py` reads the tests from an export of the commit `scripts/config/tern-sdk.json` pins, made as `scripts/oracles.py` makes it (the first run on a machine fetches the commit, and no later run needs the network).

| Port       | Tests listed                                                                                                                                                                          | Name of a line                                                                                 |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| Go         | every `Test…` and `Example…` function of every `_test.go` file under `go/`                                                                                                            | the function                                                                                   |
| Python     | every `test…` function of every `test_*.py` file of `python/tests/`, and of a `Test…` class                                                                                           | the function, `Class.function` in a class                                                      |
| Rust       | every function marked `#[test]` (or `#[rstest]`, `#[test_case]`) in `rust/src/`, `rust/tests/` and `rust/examples/`, and every doctest of those files, a `no_run` or `ignore` one too | the function, `doctest <item>` for a doctest, with `<n>` from the second doctest of an item on |
| TypeScript | every `test` and `it` call of every `*.test.ts` and `*.test.tsx` file of `typescript/test/`                                                                                           | the names of its enclosing `describe` calls and its own, joined with `>`                       |

A doctest is keyed by its file and the item it documents (`(module)` for a `//!` comment, `Type::name` for a method), so a line survives a reflow of the file. A name built at run time in a TypeScript file (a template with `${}`, or another expression) is listed by its source text, and every run prints how many there are.

A list refuses a shape it does not read, so a test cannot go unseen: the run fails when a Rust file holds more test attributes than the functions read for them, when a Go file holds a `Test`, `Example`, `Fuzz` or `Benchmark` function in another shape, and when a TypeScript file calls `test.each`, `it.skip` or another form of a test call with a suffix. A name two tests of a file share fails too, since a line could not tell them apart. The run prints how many tests each file of each port holds, so each count can be compared with one made another way.

## The ledger

`Tests/ledger.tsv` is tab separated, with a header and one line for each test, sorted by port, file, then name. A line is a row of a table a person reads with `column -t -s "$(printf '\t')"` and diffs line by line, and no test's name holds a tab; a JSON Lines file would diff as well but not read as a table. A line with an empty note has five columns, and no trailing tab; a line with a note has six. The check reads either and `--sync` writes the first form.

| Column | Holds                                                                                       |
| ------ | ------------------------------------------------------------------------------------------- |
| port   | `go`, `python`, `rust` or `typescript`                                                      |
| file   | the file of the SDK that holds the test, from the SDK's root                                |
| test   | the test's name                                                                             |
| slice  | the number of the slice that ports it                                                       |
| status | `pending`, `ported` or `not applicable`                                                     |
| note   | empty when `pending`, the Swift test's name when `ported`, the reason when `not applicable` |

Every line starts `pending`.

## The slices

A slice is a step of the SDK's plan that ports tests. The script holds this table (`SLICES` in `scripts/ledger.py`) and prints it with the counts.

| Slice | Holds                                                                                                          |
| ----- | -------------------------------------------------------------------------------------------------------------- |
| 4     | the wire frames both directions: encoding, chunks, the split of a pty's input, a blob's id                     |
| 5     | the reconciler                                                                                                 |
| 6     | a program's session as a value: handshake, surfaces, credits, blobs, and events routed to a surface and a node |
| 8     | the core of a view: props, actions, slots, handlers, and the routing of an event to a handler                  |
| 9     | builders for every kind                                                                                        |
| 10    | keys, the tty and recording                                                                                    |
| 11    | `plain`, `print` and `ask`                                                                                     |
| 13    | the five examples                                                                                              |

A Rust test's slice comes from its file, by the table `RUST_SLICES` in `scripts/ledger.py`, and the check fails for another. A doctest takes the slice of its file.

| File                                                         | Slice |
| ------------------------------------------------------------ | ----- |
| `rust/examples/`, `rust/src/lib.rs`                          | 13    |
| `rust/src/helpers.rs`, `rust/src/plain.rs`                   | 11    |
| `rust/src/input.rs`, `rust/src/wire.rs`                      | 4     |
| `rust/src/keys.rs`, `rust/src/record.rs`, `rust/src/term.rs` | 10    |
| `rust/src/reconcile.rs`                                      | 5     |
| `rust/src/session.rs`, `rust/tests/session.rs`               | 6     |
| `rust/src/ui/`                                               | 9     |

A Rust test that pins two layers takes the later one, the one its Swift test needs, by a second table, `RUST_TEST_SLICES`, which names the test and wins over its file's slice; the check fails for a name in it the port does not have. It holds six tests of `rust/src/reconcile.rs` that build their views through the core of a view (`Build::tree`, its slots, handlers and actions), so slice 8 names an end for each. Slice 5 holds the reconciler's half of each in a Swift test of `ReconcilerPortTests`, which closes no line, so that slice 8 can extend it:

| Rust test                                                   | Swift test of the reconciler's half                                      |
| ----------------------------------------------------------- | ------------------------------------------------------------------------ |
| `a_failed_render_keeps_the_last`                            | `a refused view leaves the last view, which the next reconciles against` |
| `a_render_builds_and_diffs_only_what_changed`               | `a view that changes one entry of many keeps the others as built`        |
| `pointer_actions_match_both_name_and_value`                 | `a node's actions reach the document as the view gave them`              |
| `reordered_and_inserted_children_diff_as_when_built_afresh` | `reordered and inserted children give what views reconciled afresh give` |
| `slotted_nodes_become_keyed_children_sent_by_id`            | `a view already arranged comes through with its ids`                     |
| `text_after_a_slotted_head_drops_the_child`                 | `a string prop with no child to name stays as the view gave it`          |

Every test of the Rust session that waits for a later slice, either because the value does not decide it or because it also asserts the tty, the environment, a key, a timer or the recording file (slice 10), or because it needs the core of a view (slice 8):

| Rust test                                                             | Slice | Why                                                                                  |
| --------------------------------------------------------------------- | ----- | ------------------------------------------------------------------------------------ |
| `doctest (module)`                                                    | 10    | its example connects over a tty and loops on `next`                                  |
| `probe_follows_the_environment_and_the_tmux_option`                   | 10    | it reads `TERN_TSP`, `TMUX` and tmux's option; the value takes the result as `Probe` |
| `tmux_refusing_titles_off_means_no_tsp`                               | 10    | tmux's titles are the tty layer's                                                    |
| `tmux_sends_hello_alone_and_restores_titles_on_close`                 | 10    | the titles are the tty's                                                             |
| `tmux_without_a_reply_restores_titles`                                | 10    | it restores the titles                                                               |
| `a_lone_escape_becomes_a_key_after_quiet`                             | 10    | it asserts a `Key`                                                                   |
| `a_wake_ends_an_unbounded_wait`                                       | 10    | a `Waker` breaks a blocking read, which the value never does                         |
| `close_attempts_x_and_restores_even_when_final_frame_and_resets_fail` | 10    | it asserts the tty restored and the error `close` returns                            |
| `close_flushes_closes_surfaces_undoes_modes_and_restores`             | 10    | it asserts the modes undone and the tty restored                                     |
| `da1_first_means_no_tsp_and_restores_the_tty`                         | 10    | it asserts the tty restored                                                          |
| `events_route_to_handlers_and_the_rest_reach_the_loop`                | 10    | it asserts a `Key` by name, and `on_change` is a checkbox's handler                  |
| `failed_mode_setup_resets_attempted_modes_and_restores`               | 10    | the modes are the tty's                                                              |
| `handshake_keeps_trailing_input_and_obeys_same_read_order`            | 10    | it asserts the keys `next` hands out and the tty restored                            |
| `handshake_reads_the_reply_and_enables_modes`                         | 10    | it asserts the modes written to the tty                                              |
| `recording_logs_both_directions`                                      | 10    | it asserts the recording file                                                        |
| `short_polls_do_not_flush_input_and_zero_polls_dispatch_ready_acks`   | 10    | it asserts polls with deadlines and a key                                            |
| `silence_times_out_and_restores_the_tty`                              | 10    | it asserts a timer and the tty restored                                              |
| `table_row_actions_route_with_the_row_as_item`                        | 8     | it maps a row's item to a message, through `PageSession`, `Page` and `onAction`      |

For every port, the value's half of a session test that waits for a later slice is a Swift test of `ProgramSession`'s suites whose documentation comment names the port test, and it closes no line.

A Python, Go or TypeScript test has the slice of the layer whose behaviour its assertions pin, which only the body tells (a file holds tests of the session, the keys and the terminal together); a test of a port's example program is slice 13 in every port. A test that pins two layers takes the one whose behaviour it is named for. A new test of these ports lands as `?` and the check fails until its slice is set.

The TypeScript test `slot nodes become children keyed by slot, sent as their ids` is slice 11, not 9, because it also asserts `plain()`'s output, which slice 11 holds; its Swift test of `plain` reads a card's and an overlay's slots as text, and the test of the slots as children is the Go and Python line's. The TypeScript doc test's `plain` check is a line of its Swift test of the doc.

## Porting a test

The slice that ports a test writes the Swift test and changes the test's line, in the same commit:

1. Write the Swift test in `Tests/`, named as the package names tests: backticked, in sentence form, declared as ``func `name`()`` after `@Test` (with arguments, if it has some).
2. Change the line's status to `ported` and its note to the Swift test's name, exactly as written between the backticks, with no backticks of the note's own.
3. Run `mise run ledger`. A name that no file of `Tests/` declares fails, so a renamed or deleted Swift test shows up in the line that names it.

`ported` means a test that runs: a `@Test` with `.disabled` among its arguments, inside `#if false`, or inside a type whose `@Suite` arguments hold `.disabled` (at any depth), is not a declared test. A `ported` line of a parametrized test (a `parametrize`, a `test_case`, a table of cases) covers every case of it, so the Swift test holds each one.

One Swift test closes one line of a port: two lines of one port naming one Swift test fail, and a port test that one Swift test only partly covers waits for a second Swift test. One Swift test may close lines of different ports, since the ports repeat each other's tests; every run prints how many Swift tests close how many lines, and how many of them close lines of more than one port.

A slice is closed when `mise run ledger -- --through N` passes, with N its number: it fails while any line of a slice up to N is `pending`, naming each. The ledger run without it passes with pending lines, so the gate can run it from the first slice.

## Not applicable

`not applicable` is right when a port test holds the port to something this package does differently by design, and the plan that makes the difference says so under its Decisions. A test of a language's own mechanism (a Python signal handler, a Go context) is the likely case. The note says what the difference is, in at least three words; a test that is merely hard to port, or whose subject the package has not reached yet, stays `pending`. Every run prints each `not applicable` line with its reason under the counts, so a milestone review reads them all.

## The check

`mise run ledger` first runs the script's own tests (`scripts/test-ledger.py`, on made-up sources and ledgers in a temporary folder, one case for each rule below and for each shape of a test the lists read or refuse), then reads the real ones and fails, naming each offender, when:

- a line is out of order or listed twice
- a line names a test the port does not have
- a line's slice is not the tables', for a Rust test, or is `?` or not one of the slices above, for another port
- the tables give a Rust test a slice that is not one of the slices above, or the table of Rust tests names a test the port does not have
- a line's status is none of the three, a `pending` line has a note, or a `not applicable` line has a reason of fewer than three words
- a `ported` line names a test that no file under `Tests/` declares and runs
- a port's test has no line
- two `ported` lines of one port name one Swift test
- a list meets a shape of a test it does not read

Every run prints the tests each file holds, the slices, the counts by port, slice and status, how many Swift tests close how many lines, and the `not applicable` lines. `mise run check` runs it, and `mise run ledger -- --through N` is how a slice is closed.

## A new release of the SDKs

A new release is a new commit in `scripts/config/tern-sdk.json`. After it moves, `mise run ledger` fails naming each new test (no line) and each test that went (a line the port does not have, or a name in `RUST_TEST_SLICES`). `mise run ledger -- --sync` adds a `pending` line for each new test, with the tables' slice for a Rust test and `?` for another port's, which the check fails until someone reads the test's body and sets the slice. A line of a test that went is removed by hand, after reading what its status was: a `ported` line of a deleted test leaves a Swift test the SDK no longer holds to account.
