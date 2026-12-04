#!/usr/bin/env python3
"""Check scripts/ledger.py on a tiny made-up export of the SDKs and a made-up ledger.

Each rule the ledger's check holds is shown failing by one change to a ledger that passes,
and the passing cases are shown passing; each shape of test the discovery reads, or refuses,
has a case of its own. Nothing here reads the pinned SDKs or the real ledger;
`mise run ledger` runs this first.
"""

from __future__ import annotations

import tempfile
import unittest
from pathlib import Path
from unittest import mock

import ledger
import oracles
from ledger import HEADER, Entry

FILES = {
    "rust/src/wire.rs": """
#[cfg(test)]
mod tests {
    #[test]
    fn decodes_a_frame() {}
    // #[test]
    // fn was_a_test() {}
    #[test]
    #[should_panic]
    fn rejects_a_frame() {}
    fn helper() {}
}
""",
    "rust/src/ui/mod.rs": "#[test]\nfn builds_a_node() {}\n",
    "rust/examples/chat.rs": "#[test]\nfn edits_code_points() {}\n",
    "rust/tests/session.rs": "#[test]\nasync fn opens_a_surface() {}\n",
    "python/tests/test_regressions.py": """
def test_keys_drop() -> None:
    def test_nested() -> None: ...
    ...
def helper() -> None: ...
""",
    "python/tests/test_wire.py": """
class TestFrames:
    def test_chunks(self) -> None: ...
    def helper(self) -> None: ...
""",
    "go/tern/session_regression_test.go": """package tern
func TestClose(t *testing.T) {}
func TestMain(m *testing.M) {}
func helper(t *testing.T) {}
""",
    "go/tern/keys_test.go": "package tern\nfunc ExampleKey() {}\n",
    "typescript/test/session.test.ts": """
describe('connect', () => {
   test('opens a surface', async () => {})
   describe('inside tmux', () => {
      test("probes only on a draw", () => {})
   })
})
""",
}

SWIFT = """
import Testing

@Suite
struct Made {
    @Test func `a real test`() {}
    @Test(arguments: [(1, "odd"), (2, "even")])
    @MainActor func `a test with arguments`(n: Int, text: String) {}
    // @Test func `a commented test`() {}
    func `not a test`() {}
    let text = "// @Test func `in a string`()"
    @Test(.disabled("never runs")) func `a disabled test`() {}
    @Test(.tags(.wire), .disabled) func `another disabled test`() {}
    #if false
    @Test func `a test in dead code`() {}
    #if true
    @Test func `a test nested in dead code`() {}
    #endif
    #else
    @Test func `a test in the else of false`() {}
    #endif
    #if true
    @Test func `a test in live code`() {}
    #else
    @Test func `a test in the else of true`() {}
    #endif
    #if os(macOS)
    @Test func `a conditional test`() {}
    #endif
}

@Suite("off", .disabled("never runs"))
struct Off {
    @Test func `a test in a disabled suite`() {}
    @Suite struct Inner {
        @Test func `a test in a suite nested in a disabled one`() {}
    }
    let text = "}"
    @Test func `a test after a brace in a string of a disabled suite`() {}
}

@Suite(.tags(.wire))
struct On {
    @Test func `a test in an enabled suite`() {}
    @Suite(.disabled) struct Nested {
        @Test func `a test in a disabled suite nested in an enabled one`() {}
    }
    @Test func `a test after a disabled suite nested in an enabled one`() {}
}
"""

LIVE_SWIFT = {
    "a real test",
    "a test with arguments",
    "a test in the else of false",
    "a test in live code",
    "a conditional test",
    "a test in an enabled suite",
    "a test after a disabled suite nested in an enabled one",
}

ROWS = sorted(
    [
        ("go", "go/tern/keys_test.go", "ExampleKey", "10"),
        ("go", "go/tern/session_regression_test.go", "TestClose", "6"),
        ("python", "python/tests/test_regressions.py", "test_keys_drop", "10"),
        ("python", "python/tests/test_wire.py", "TestFrames.test_chunks", "4"),
        ("rust", "rust/examples/chat.rs", "edits_code_points", "13"),
        ("rust", "rust/src/ui/mod.rs", "builds_a_node", "9"),
        ("rust", "rust/src/wire.rs", "decodes_a_frame", "4"),
        ("rust", "rust/src/wire.rs", "rejects_a_frame", "4"),
        ("rust", "rust/tests/session.rs", "opens_a_surface", "6"),
        ("typescript", "typescript/test/session.test.ts", "connect > inside tmux > probes only on a draw", "6"),
        ("typescript", "typescript/test/session.test.ts", "connect > opens a surface", "6"),
    ]
)


def text_of(rows: list[tuple[str, ...]]) -> str:
    return "\n".join(["\t".join(HEADER), *("\t".join(row) for row in rows)]) + "\n"


def export(files: dict[str, str], into: Path) -> Path:
    for name, content in files.items():
        path = into / "sdk" / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
    return into / "sdk"


class Fixture(unittest.TestCase):
    def setUp(self) -> None:
        self.directory = tempfile.TemporaryDirectory(prefix="test-ledger.")
        self.addCleanup(self.directory.cleanup)
        root = Path(self.directory.name)
        self.root = root
        sdk = export(FILES, root)
        (root / "Tests").mkdir()
        (root / "Tests" / "MadeTests.swift").write_text(SWIFT)
        self.found = ledger.port_tests(sdk)
        self.swift = ledger.swift_tests(root / "Tests")
        # The tests of this export are not Stencil's, so the table of tests is the fixture's.
        patcher = mock.patch.object(ledger, "RUST_TEST_SLICES", {})
        patcher.start()
        self.addCleanup(patcher.stop)

    def rows(self, **changes: tuple[str, ...]) -> list[tuple[str, ...]]:
        """The passing ledger with a status and a note set for the tests named."""
        return [(*row, *changes.get(row[2], ("pending", ""))) for row in ROWS]

    def problems(self, rows: list[tuple[str, ...]]) -> list[str]:
        entries, shape = ledger.parse_ledger(text_of(rows), "ledger.tsv")
        return shape + ledger.check(entries, self.found, self.swift, "ledger.tsv")

    def entries(self, rows: list[tuple[str, ...]]) -> list[Entry]:
        entries, shape = ledger.parse_ledger(text_of(rows), "ledger.tsv")
        self.assertEqual(shape, [])
        return entries

    def through(self, rows: list[tuple[str, ...]], limit: int) -> list[str]:
        return ledger.through(self.entries(rows), limit, "ledger.tsv")

    def assertOnly(self, problems: list[str], *needles: str) -> None:
        self.assertEqual(len(problems), len(needles), problems)
        for problem, needle in zip(problems, needles):
            self.assertIn(needle, problem)

    def names(self, files: dict[str, str], port: str) -> list[str]:
        """The names of a port's tests in a made-up export of only `files`."""
        with tempfile.TemporaryDirectory(prefix="test-ledger.") as name:
            found = ledger.port_tests(export(files, Path(name)))
        return [test.name for test in found if test.port == port]


class Discovery(Fixture):
    def test_the_tests_the_ports_hold(self) -> None:
        self.assertEqual(
            [test.key for test in self.found],
            [(port, file, name) for port, file, name, _ in ROWS],
        )

    def test_swift_tests_are_those_declared_after_test_that_run(self) -> None:
        self.assertEqual(self.swift, LIVE_SWIFT)

    def test_a_name_two_tests_of_a_file_share_is_a_failure(self) -> None:
        with self.assertRaisesRegex(oracles.Failure, "2 tests named same"):
            self.names({"rust/src/wire.rs": "#[test] fn same() {}\n#[test] fn same() {}\n"}, "rust")

    def test_rust_attributes_that_hold_a_bracket(self) -> None:
        source = """
#[test]
#[should_panic(expected = "index [0] out")]
fn panics_with_a_bracket() {}
#[test]
#[ignore = "flaky]"]
fn is_ignored_with_a_bracket() {}
#[test] #[cfg(unix)]
fn two_attributes_on_a_line() {}
"""
        self.assertEqual(
            self.names({"rust/src/wire.rs": source}, "rust"),
            ["is_ignored_with_a_bracket", "panics_with_a_bracket", "two_attributes_on_a_line"],
        )

    def test_other_rust_test_attributes(self) -> None:
        source = """
#[tokio::test]
async fn runs_on_tokio() {}
#[test_case(1)]
fn takes_a_case() {}
#[rstest]
fn takes_a_fixture() {}
#[tokio::test(flavor = "multi_thread")]
async fn takes_arguments() {}
"""
        self.assertEqual(
            self.names({"rust/src/wire.rs": source}, "rust"),
            ["runs_on_tokio", "takes_a_case", "takes_a_fixture", "takes_arguments"],
        )

    def test_rust_comments_and_modifiers_between_attribute_and_function(self) -> None:
        source = """
#[test]
/* a block /* nested */ comment */
fn after_a_block_comment() {}
#[test]
// a line comment
pub(crate) const fn after_modifiers() {}
#[test]
async unsafe fn after_more_modifiers() {}
"""
        self.assertEqual(
            self.names({"rust/src/wire.rs": source}, "rust"),
            ["after_a_block_comment", "after_modifiers", "after_more_modifiers"],
        )

    def test_a_test_attribute_in_a_string_or_comment_is_not_a_test(self) -> None:
        source = '''
const A: &str = r#"
#[test]
fn in_a_raw_string() {}
"#;
const B: &str = "#[test] fn in_a_string() {}";
/* #[test]
fn in_a_block_comment() {} */
// #[test] fn in_a_line_comment() {}
/// #[test] fn in_a_doc_comment() {}
const C: char = '"';
#[test]
fn after_a_quote_in_a_char() {}
fn lifetime<'a>(x: &'a str) -> &'a str { x }
#[test]
fn after_a_lifetime() {}
'''
        self.assertEqual(
            self.names({"rust/src/wire.rs": source}, "rust"),
            ["after_a_lifetime", "after_a_quote_in_a_char"],
        )

    def test_a_test_attribute_with_no_function_stops_the_run(self) -> None:
        for source in ("#[test]\nstruct NotAFunction;\n", "#[test]\nfn $name() {}\n"):
            with self.subTest(source=source):
                with self.assertRaisesRegex(oracles.Failure, "1 test attributes"):
                    self.names({"rust/src/wire.rs": source}, "rust")

    def test_every_rust_file_of_the_test_folders_is_read(self) -> None:
        files = {
            "rust/tests/other.rs": "#[test]\nfn is_new() {}\n",
            "rust/examples/ask.rs": "#[test]\nfn asks() {}\n",
        }
        self.assertEqual(self.names(files, "rust"), ["asks", "is_new"])

    def test_rust_doctests_are_named_by_their_item(self) -> None:
        source = '''//! The module.
//!
//! ```
//! assert!(true);
//! ```

/// Encodes.
///
/// ```no_run
/// encode();
/// ```
///
/// ```text
/// not a doctest
/// ```
///
/// ```
/// encode();
/// ```
#[inline]
pub fn encode() {}

/// A macro.
///
/// ```ignore
/// spans![];
/// ```
#[macro_export]
macro_rules! spans { () => {} }

pub struct Key;

impl<M> Key<M> {
    /// Whether.
    ///
    /// ```rust,no_run
    /// Key::is();
    /// ```
    pub fn is(&self) {}
}

const NOT: &str = "/// ```\\n/// assert!(false);\\n/// ```";
'''
        self.assertEqual(
            self.names({"rust/src/wire.rs": source}, "rust"),
            [
                "doctest (module)",
                "doctest Key::is",
                "doctest encode",
                "doctest encode 2",
                "doctest spans",
            ],
        )

    def test_a_doctest_fence_that_never_ends_stops_the_run(self) -> None:
        with self.assertRaisesRegex(oracles.Failure, "never ends"):
            self.names({"rust/src/wire.rs": "/// ```\n/// code\npub fn f() {}\n"}, "rust")

    def test_a_block_doc_comment_stops_the_run(self) -> None:
        with self.assertRaisesRegex(oracles.Failure, "block doc comment"):
            self.names({"rust/src/wire.rs": "/** ```\ncode\n``` */\npub fn f() {}\n"}, "rust")

    def test_every_python_test_file_and_class_method_is_read(self) -> None:
        files = {
            "python/tests/test_a.py": "def test_one(): ...\nasync def test_two(): ...\n",
            "python/tests/test_b.py": "def test_one(): ...\nclass TestG:\n    def test_x(self): ...\n",
            "python/tests/conftest.py": "def test_not_in_a_test_file(): ...\n",
        }
        self.assertEqual(self.names(files, "python"), ["test_one", "test_two", "TestG.test_x", "test_one"])

    def test_every_go_test_and_example_of_every_file_is_read(self) -> None:
        files = {
            "go/a_test.go": "package a\nfunc TestA(t *testing.T) {\n}\nfunc ExampleA() {\n}\n"
            "func TestMain(m *testing.M) {}\n",
            "go/b/c_test.go": "package b\nfunc TestB(x *testing.T) {}\nfunc Example() {}\n",
            "go/b/not.go": "package b\nfunc TestNot(t *testing.T) {}\n",
        }
        self.assertEqual(self.names(files, "go"), ["ExampleA", "TestA", "Example", "TestB"])

    def test_a_go_benchmark_or_fuzz_stops_the_run(self) -> None:
        for function in ("BenchmarkA(b *testing.B)", "FuzzA(f *testing.F)", "TestA[T any](t *testing.T)"):
            with self.subTest(function=function):
                with self.assertRaisesRegex(oracles.Failure, "does not read"):
                    self.names({"go/a_test.go": f"package a\nfunc {function} {{}}\n"}, "go")

    def test_typescript_tests_are_named_by_their_describes(self) -> None:
        source = """
import { test } from 'bun:test';
// test('in a comment', () => {})
test('it\\'s a quote', () => { /don't/.test(x) })
describe('a', () => {
   it("b", () => {
      expect(`test('in a template')`).toBe(1)
   })
   describe(`c`, () => { test("d", () => {}) })
})
test('after', () => {})
const jsx = <text>don't</text>
test('after an apostrophe', () => {})
"""
        files = {"typescript/test/x.test.ts": source, "typescript/test/y.test.tsx": "test('y', () => {})\n"}
        self.assertEqual(
            self.names(files, "typescript"),
            [
                "a > b",
                "a > c > d",
                "after",
                "after an apostrophe",
                "it's a quote",
                "y",
            ],
        )

    def test_typescript_names_built_at_run_time_are_listed_and_counted(self) -> None:
        source = "for (const x of xs) { test(`case ${x}`, () => {}) }\ntest(name, () => {})\n"
        with tempfile.TemporaryDirectory(prefix="test-ledger.") as name:
            sdk = export({"typescript/test/x.test.ts": source}, Path(name))
            found = ledger.port_tests(sdk)
            self.assertEqual(ledger.run_time_names(sdk), 2)
        self.assertEqual([test.name for test in found], ["`case ${x}`", "name"])

    def test_a_typescript_test_form_it_does_not_read_stops_the_run(self) -> None:
        for call in ("test.each([1])('x', () => {})", "test.skip('x', () => {})", "describe.only('x', () => {})"):
            with self.subTest(call=call):
                with self.assertRaisesRegex(oracles.Failure, "does not read"):
                    self.names({"typescript/test/x.test.ts": call + "\n"}, "typescript")


class Rules(Fixture):
    def test_a_complete_ledger_passes(self) -> None:
        self.assertEqual(self.problems(self.rows()), [])

    def test_a_port_test_with_no_line_fails(self) -> None:
        rows = self.rows()
        del rows[3]
        self.assertOnly(
            self.problems(rows),
            "python python/tests/test_wire.py TestFrames.test_chunks: no ledger line",
        )

    def test_a_line_naming_a_test_the_port_lacks_fails(self) -> None:
        rows = sorted([*self.rows(), ("rust", "rust/src/wire.rs", "made_up", "4", "pending", "")])
        self.assertOnly(self.problems(rows), "made_up: the port has no such test")

    def test_ported_naming_no_swift_test_fails(self) -> None:
        rows = self.rows(decodes_a_frame=("ported", "a test nobody wrote"))
        self.assertOnly(
            self.problems(rows), "decodes_a_frame: no file of Tests/ declares a test named"
        )

    def test_ported_naming_a_commented_or_undeclared_test_fails(self) -> None:
        for name in ("a commented test", "not a test", "in a string", "`a real test`", ""):
            with self.subTest(name=name):
                rows = self.rows(decodes_a_frame=("ported", name))
                self.assertOnly(self.problems(rows), "no file of Tests/ declares")

    def test_ported_naming_a_test_that_is_disabled_or_in_dead_code_fails(self) -> None:
        for name in (
            "a disabled test",
            "another disabled test",
            "a test in dead code",
            "a test nested in dead code",
            "a test in the else of true",
            "a test in a disabled suite",
            "a test in a suite nested in a disabled one",
            "a test after a brace in a string of a disabled suite",
            "a test in a disabled suite nested in an enabled one",
        ):
            with self.subTest(name=name):
                rows = self.rows(decodes_a_frame=("ported", name))
                self.assertOnly(self.problems(rows), "that runs")

    def test_ported_naming_a_real_test_passes(self) -> None:
        for name in sorted(LIVE_SWIFT):
            with self.subTest(name=name):
                rows = self.rows(decodes_a_frame=("ported", name))
                self.assertEqual(self.problems(rows), [])

    def test_two_lines_of_one_port_naming_one_swift_test_fail(self) -> None:
        rows = self.rows(
            decodes_a_frame=("ported", "a real test"), rejects_a_frame=("ported", "a real test")
        )
        self.assertOnly(self.problems(rows), "rejects_a_frame: the Swift test `a real test` also closes line")

    def test_one_swift_test_may_close_lines_of_different_ports(self) -> None:
        rows = self.rows(
            decodes_a_frame=("ported", "a real test"), TestClose=("ported", "a real test")
        )
        self.assertEqual(self.problems(rows), [])
        entries = self.entries(rows)
        self.assertEqual(
            ledger.closing(entries),
            "ported lines: 2, closed by 1 Swift tests; 1 of those tests close lines of more than one port",
        )

    def test_closing_counts_swift_tests_and_the_lines_they_close(self) -> None:
        rows = self.rows(
            decodes_a_frame=("ported", "a real test"),
            rejects_a_frame=("ported", "a test with arguments"),
        )
        self.assertEqual(
            ledger.closing(self.entries(rows)),
            "ported lines: 2, closed by 2 Swift tests; 0 of those tests close lines of more than one port",
        )

    def test_not_applicable_needs_a_reason(self) -> None:
        for reason in ("", "no", "by design"):
            with self.subTest(reason=reason):
                rows = self.rows(decodes_a_frame=("not applicable", reason))
                self.assertOnly(self.problems(rows), "needs a reason of at least 3 words")
        rows = self.rows(decodes_a_frame=("not applicable", "the plan reads files differently"))
        self.assertEqual(self.problems(rows), [])

    def test_every_not_applicable_line_is_printed_with_its_reason(self) -> None:
        rows = self.rows(
            decodes_a_frame=("not applicable", "the plan reads files differently"),
            TestClose=("not applicable", "a Go context"),
        )
        printed = ledger.not_applicable(self.entries(rows))
        self.assertEqual(
            printed.split("\n"),
            [
                "not applicable: 2 lines",
                "  go go/tern/session_regression_test.go TestClose: a Go context",
                "  rust rust/src/wire.rs decodes_a_frame: the plan reads files differently",
            ],
        )
        self.assertEqual(ledger.not_applicable([]), "not applicable: 0 lines")

    def test_a_rust_slice_must_be_the_tables(self) -> None:
        rows = self.rows()
        rows[4] = (*rows[4][:3], "5", *rows[4][4:])
        self.assertOnly(self.problems(rows), "slice 5, but the table says 13")
        rows = self.rows()
        rows[6] = (*rows[6][:3], "10", *rows[6][4:])
        self.assertOnly(self.problems(rows), "slice 10, but the table says 4")

    def test_a_rust_test_in_the_test_table_takes_its_slice_and_must_still_exist(self) -> None:
        ledger.RUST_TEST_SLICES[("rust/src/wire.rs", "rejects_a_frame")] = 6
        self.assertOnly(self.problems(self.rows()), "slice 4, but the table says 6")
        rows = self.rows()
        rows[7] = (*rows[7][:3], "6", *rows[7][4:])
        self.assertEqual(self.problems(rows), [])
        ledger.RUST_TEST_SLICES[("rust/src/wire.rs", "renamed_away")] = 6
        self.assertOnly(
            self.problems(rows),
            "the test slice table names rust rust/src/wire.rs renamed_away, which the port has not",
        )

    def test_a_rust_slice_the_tables_give_must_be_one_of_the_slices(self) -> None:
        ledger.RUST_TEST_SLICES[("rust/src/wire.rs", "rejects_a_frame")] = 99
        rows = self.rows()
        rows[7] = (*rows[7][:3], "99", *rows[7][4:])
        self.assertOnly(self.problems(rows), "slice `99` is none of")

    def test_a_python_go_or_typescript_slice_is_one_of_the_tables(self) -> None:
        rows = self.rows()
        rows[0] = (*rows[0][:3], "?", *rows[0][4:])
        rows[1] = (*rows[1][:3], "7", *rows[1][4:])
        rows[2] = (*rows[2][:3], "2", *rows[2][4:])
        self.assertOnly(
            self.problems(rows), "slice not set", "slice `7` is none of", "slice `2` is none of"
        )

    def test_a_slice_of_odd_digits_is_a_problem_not_a_crash(self) -> None:
        rows = self.rows()
        rows[0] = (*rows[0][:3], "\u00b2", *rows[0][4:])
        rows[1] = (*rows[1][:3], "\u0664", *rows[1][4:])
        self.assertOnly(self.problems(rows), "slice `\u00b2` is none of", "slice `\u0664` is none of")
        odd = [line for line in self.through(rows, 13) if "ExampleKey" in line or "TestClose" in line]
        self.assertEqual(odd, [])
        self.assertIn("\u00b2", ledger.counts(self.entries(rows)))

    def test_a_status_is_one_of_three(self) -> None:
        rows = self.rows(decodes_a_frame=("done", ""))
        self.assertOnly(self.problems(rows), "status `done` is none of")

    def test_a_pending_line_has_no_note(self) -> None:
        rows = self.rows(decodes_a_frame=("pending", "later"))
        self.assertOnly(self.problems(rows), "is `pending` but has a note")

    def test_lines_are_sorted_and_listed_once(self) -> None:
        rows = self.rows()
        rows[3], rows[4] = rows[4], rows[3]
        self.assertOnly(self.problems(rows), "out of order")
        rows = self.rows()
        rows.insert(6, rows[5])
        self.assertOnly(self.problems(rows), "listed twice")

    def test_a_rust_file_with_no_slice_fails(self) -> None:
        with tempfile.TemporaryDirectory(prefix="test-ledger.") as name:
            sdk = export({"rust/tests/other.rs": "#[test]\nfn odd() {}\n"}, Path(name))
            found = ledger.port_tests(sdk)
        entries, _ = ledger.parse_ledger(
            text_of([("rust", "rust/tests/other.rs", "odd", "4", "pending", "")]), "l"
        )
        problems = ledger.check(entries, found, self.swift, "l")
        self.assertOnly(problems, "the slice table holds no slice for rust/tests/other.rs")


class Shape(Fixture):
    def test_a_line_holds_five_columns_or_six_when_it_has_a_note(self) -> None:
        text = text_of(self.rows(decodes_a_frame=("ported", "a real test")))
        without_note = text.replace("\tpending\t\n", "\tpending\n")
        for text in (text, without_note):
            entries, shape = ledger.parse_ledger(text, "ledger.tsv")
            self.assertEqual((len(entries), shape), (len(ROWS), []))
            self.assertEqual({entry.note for entry in entries}, {"", "a real test"})

    def test_a_line_of_another_width_fails(self) -> None:
        for line in ("a\tb\tc\td", "a\tb\tc\td\te\tf\tg"):
            with self.subTest(line=line):
                entries, shape = ledger.parse_ledger("\t".join(HEADER) + "\n" + line + "\n", "l")
                self.assertEqual(entries, [])
                self.assertOnly(shape, "columns, not 5 or 6")

    def test_a_ledger_with_no_header_or_final_newline_has_no_lines(self) -> None:
        self.assertOnly(ledger.parse_ledger("a\tb\n", "l")[1], "must be the header")
        self.assertOnly(ledger.parse_ledger("\t".join(HEADER), "l")[1], "does not end in a newline")

    def test_a_line_is_written_with_no_trailing_tab_when_its_note_is_empty(self) -> None:
        entries = self.entries(self.rows(decodes_a_frame=("ported", "a real test")))
        lines = [entry.line() for entry in entries]
        self.assertFalse(any(line.endswith("\t") for line in lines))
        self.assertIn("rust\trust/src/wire.rs\tdecodes_a_frame\t4\tported\ta real test", lines)
        self.assertIn("rust\trust/src/wire.rs\trejects_a_frame\t4\tpending", lines)


class Through(Fixture):
    def test_pending_lines_up_to_the_slice_fail_and_name_each(self) -> None:
        rows = self.rows()
        problems = self.through(rows, 4)
        self.assertEqual(len(problems), 3)
        self.assertIn("rejects_a_frame: pending in slice 4", problems[2])
        self.assertEqual(len(self.through(rows, 6)), 7)
        self.assertEqual(self.through(rows, 3), [])

    def test_ported_and_not_applicable_lines_close_a_slice(self) -> None:
        rows = self.rows(
            decodes_a_frame=("ported", "a real test"),
            rejects_a_frame=("not applicable", "the SDK does this differently"),
            **{"TestFrames.test_chunks": ("ported", "a test in live code")},
        )
        self.assertEqual(self.through(rows, 4), [])


class Sync(Fixture):
    def test_missing_tests_are_added_pending_with_a_slice_and_sorted(self) -> None:
        rows = self.rows(decodes_a_frame=("ported", "a real test"))
        del rows[5], rows[0]
        entries, _ = ledger.parse_ledger(text_of(rows), "ledger.tsv")
        text, added = ledger.synced(entries, self.found)
        self.assertEqual([test.name for test in added], ["ExampleKey", "builds_a_node"])
        again, shape = ledger.parse_ledger(text, "ledger.tsv")
        self.assertEqual(shape, [])
        self.assertEqual([entry.key for entry in again], [test.key for test in self.found])
        by_name = {entry.test: entry for entry in again}
        self.assertEqual(
            (by_name["builds_a_node"].slice, by_name["builds_a_node"].status), ("9", "pending")
        )
        self.assertEqual(
            (by_name["ExampleKey"].slice, by_name["ExampleKey"].status), ("?", "pending")
        )
        self.assertEqual(by_name["decodes_a_frame"].note, "a real test")

    def test_a_synced_file_has_no_trailing_tab(self) -> None:
        entries, _ = ledger.parse_ledger(text_of([]), "ledger.tsv")
        text, _ = ledger.synced(entries, self.found)
        self.assertNotIn("\t\n", text)
        self.assertIn("rust/src/ui/mod.rs\tbuilds_a_node\t9\tpending\n", text)


class Counts(Fixture):
    def test_counts_by_port_slice_and_status(self) -> None:
        rows = self.rows(decodes_a_frame=("ported", "a real test"))
        rows = [row for row in rows if row[0] == "rust"]
        entries, _ = ledger.parse_ledger(text_of(rows), "ledger.tsv")
        printed = [line.split() for line in ledger.counts(entries).splitlines()]
        self.assertEqual(printed[0], ["port", "slice", "pending", "ported", "not", "applicable", "total"])
        self.assertIn(["rust", "4", "1", "1", "0", "2"], printed)
        self.assertEqual(printed[-1], ["all", "4", "1", "0", "5"])

    def test_the_slice_table_names_every_slice_in_order(self) -> None:
        legend = ledger.slice_legend().splitlines()
        self.assertEqual([int(line.split()[1]) for line in legend], [4, 5, 6, 8, 9, 10, 11, 13])
        self.assertIn("the reconciler", legend[1])

    def test_the_files_table_counts_each_file_and_port(self) -> None:
        printed = ledger.files_table(self.found).splitlines()
        split = [line.split() for line in printed]
        self.assertIn(["rust", "rust/src/wire.rs", "2"], split)
        self.assertIn(["rust", "5"], split)


class Store(unittest.TestCase):
    def test_the_ledger_fetches_through_the_stores_one_function_under_its_own_name(self) -> None:
        commit = "a" * 40
        with tempfile.TemporaryDirectory(prefix="test-ledger.") as name:
            with mock.patch.object(oracles, "ROOT", Path(name)), mock.patch.object(
                oracles, "read_pin", return_value=("https://example.invalid/sdk", commit)
            ), mock.patch.object(oracles, "fetch") as fetch, mock.patch.object(
                oracles, "verify"
            ) as verify, mock.patch.object(oracles, "export") as export_:
                ledger.sdk_export(Path(name) / "out")
                store = Path(name) / ".tools" / "tern-sdk" / f"{commit}.git"
                fetch.assert_called_once_with("https://example.invalid/sdk", commit, store, "ledger")
                verify.assert_not_called()
                export_.assert_called_once_with(store, commit, Path(name) / "out")
                store.mkdir(parents=True)
                fetch.reset_mock()
                ledger.sdk_export(Path(name) / "out")
                fetch.assert_not_called()
                verify.assert_called_once_with(store, commit)


if __name__ == "__main__":
    unittest.main()
