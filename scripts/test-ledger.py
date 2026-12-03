#!/usr/bin/env python3
"""Check scripts/ledger.py on a tiny made-up export of the SDKs and a made-up ledger.

Each rule the ledger's check holds is shown failing by one change to a ledger that passes,
and the passing cases are shown passing. Nothing here reads the pinned SDKs or the real
ledger; `mise run ledger` runs this first.
"""

from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

import ledger
from ledger import HEADER, Entry, PortTest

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
    "rust/src/ui/mod.rs": "#[test] fn builds_a_node() {}\n",
    "rust/src/lib.rs": "pub fn nothing() {}\n",
    "rust/tests/session.rs": "#[test]\nasync fn opens_a_surface() {}\n",
    "python/tests/test_regressions.py": """
def test_keys_drop() -> None:
    def test_nested() -> None: ...

def helper() -> None: ...
""",
    "go/tern/session_regression_test.go": """package tern

func TestClose(t *testing.T) {}
func TestMain(m *testing.M) {}
func helper(t *testing.T) {}
""",
}

SWIFT = """
import Testing

@Suite
struct Made {
  @Test
  func `a real test`() {}

  @Test(arguments: [(1, "(odd"), (2, "even")])
  @MainActor
  func `a test with arguments`(n: Int, text: String) {}

  // @Test func `a commented test`() {}

  func `not a test`() {}

  let text = "// @Test func `in a string`()"
}
"""

ROWS = [
    ("go", "go/tern/session_regression_test.go", "TestClose", "6"),
    ("python", "python/tests/test_regressions.py", "test_keys_drop", "10"),
    ("rust", "rust/src/ui/mod.rs", "builds_a_node", "9"),
    ("rust", "rust/src/wire.rs", "decodes_a_frame", "4"),
    ("rust", "rust/src/wire.rs", "rejects_a_frame", "4"),
    ("rust", "rust/tests/session.rs", "opens_a_surface", "6"),
]


def text_of(rows: list[tuple[str, ...]]) -> str:
    return "\n".join(["\t".join(HEADER), *("\t".join(row) for row in rows)]) + "\n"


class Fixture(unittest.TestCase):
    def setUp(self) -> None:
        self.directory = tempfile.TemporaryDirectory(prefix="test-ledger.")
        self.addCleanup(self.directory.cleanup)
        root = Path(self.directory.name)
        for name, content in FILES.items():
            (root / "sdk" / name).parent.mkdir(parents=True, exist_ok=True)
            (root / "sdk" / name).write_text(content)
        (root / "Tests").mkdir()
        (root / "Tests" / "MadeTests.swift").write_text(SWIFT)
        self.found = ledger.port_tests(root / "sdk")
        self.swift = ledger.swift_tests(root / "Tests")

    def rows(self, **changes: tuple[str, str]) -> list[tuple[str, ...]]:
        """The passing ledger with a status and a note set for the tests named."""
        return [
            (*row, *changes.get(row[2], ("pending", "")))
            for row in ROWS
        ]

    def problems(self, rows: list[tuple[str, ...]]) -> list[str]:
        entries, shape = ledger.parse_ledger(text_of(rows), "ledger.tsv")
        return shape + ledger.check(entries, self.found, self.swift, "ledger.tsv")

    def through(self, rows: list[tuple[str, ...]], limit: int) -> list[str]:
        entries, _ = ledger.parse_ledger(text_of(rows), "ledger.tsv")
        return ledger.through(entries, limit, "ledger.tsv")

    def assertOnly(self, problems: list[str], *needles: str) -> None:
        self.assertEqual(len(problems), len(needles), problems)
        for problem, needle in zip(problems, needles):
            self.assertIn(needle, problem)


class Discovery(Fixture):
    def test_the_tests_the_ports_hold(self) -> None:
        self.assertEqual(
            [test.key for test in self.found],
            [(port, file, name) for port, file, name, _ in ROWS],
        )

    def test_swift_tests_are_those_declared_after_test(self) -> None:
        self.assertEqual(self.swift, {"a real test", "a test with arguments"})

    def test_a_name_two_tests_of_a_file_share_is_a_failure(self) -> None:
        path = Path(self.directory.name) / "sdk" / "rust" / "src" / "wire.rs"
        path.write_text("#[test] fn same() {}\n#[test] fn same() {}\n")
        with self.assertRaisesRegex(ledger.oracles.Failure, "2 tests named same"):
            ledger.port_tests(path.parents[2])


class Rules(Fixture):
    def test_a_complete_ledger_passes(self) -> None:
        self.assertEqual(self.problems(self.rows()), [])

    def test_a_port_test_with_no_line_fails(self) -> None:
        rows = self.rows()
        del rows[3]
        self.assertOnly(
            self.problems(rows), "rust rust/src/wire.rs decodes_a_frame: no ledger line"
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

    def test_ported_naming_a_real_swift_test_passes(self) -> None:
        for name in ("a real test", "a test with arguments"):
            with self.subTest(name=name):
                rows = self.rows(decodes_a_frame=("ported", name))
                self.assertEqual(self.problems(rows), [])

    def test_not_applicable_needs_a_reason(self) -> None:
        for reason in ("", "no", "by design"):
            with self.subTest(reason=reason):
                rows = self.rows(decodes_a_frame=("not applicable", reason))
                self.assertOnly(self.problems(rows), "needs a reason of at least 3 words")
        rows = self.rows(decodes_a_frame=("not applicable", "the plan reads files differently"))
        self.assertEqual(self.problems(rows), [])

    def test_a_rust_slice_must_be_the_tables(self) -> None:
        rows = self.rows()
        rows[3] = (*rows[3][:3], "5", *rows[3][4:])
        self.assertOnly(self.problems(rows), "slice 5, but the table says 4")
        rows = self.rows()
        rows[2] = (*rows[2][:3], "10", *rows[2][4:])
        self.assertOnly(self.problems(rows), "slice 10, but the table says 9")

    def test_a_python_or_go_slice_is_one_of_the_plans_and_set(self) -> None:
        rows = self.rows()
        rows[0] = (*rows[0][:3], "?", *rows[0][4:])
        rows[1] = (*rows[1][:3], "7", *rows[1][4:])
        self.assertOnly(self.problems(rows), "slice not set", "slice `7` is none of")

    def test_a_status_is_one_of_three(self) -> None:
        rows = self.rows(decodes_a_frame=("done", ""))
        self.assertOnly(self.problems(rows), "status `done` is none of")

    def test_a_pending_line_has_no_note(self) -> None:
        rows = self.rows(decodes_a_frame=("pending", "later"))
        self.assertOnly(self.problems(rows), "a pending line has no note")

    def test_lines_are_sorted_and_listed_once(self) -> None:
        rows = self.rows()
        rows[3], rows[4] = rows[4], rows[3]
        self.assertOnly(self.problems(rows), "decodes_a_frame: out of order")
        self.assertOnly(self.problems([*self.rows(), self.rows()[5]]), "listed twice")

    def test_a_malformed_line_fails(self) -> None:
        text = text_of(self.rows()).replace("\t4\tpending", "\t4", 1)
        entries, shape = ledger.parse_ledger(text, "ledger.tsv")
        self.assertEqual(len(entries), len(ROWS) - 1)
        self.assertOnly(shape, "has 5 columns, not 6")
        self.assertEqual(ledger.parse_ledger("a\tb\n", "ledger.tsv")[0], [])
        self.assertOnly(ledger.parse_ledger("a\tb\n", "ledger.tsv")[1], "must be the header")

    def test_a_rust_file_with_no_slice_fails(self) -> None:
        path = Path(self.directory.name) / "sdk" / "rust" / "src" / "lib.rs"
        path.write_text("#[test] fn odd() {}\n")
        found = ledger.port_tests(path.parents[2])
        entries, _ = ledger.parse_ledger(
            text_of(sorted([*self.rows(), ("rust", "rust/src/lib.rs", "odd", "4", "pending", "")])), "l"
        )
        problems = ledger.check(entries, found, self.swift, "l")
        self.assertOnly(problems, "the slice table holds no slice for rust/src/lib.rs")


class Through(Fixture):
    def test_pending_lines_up_to_the_slice_fail_and_name_each(self) -> None:
        rows = self.rows()
        self.assertOnly(
            self.through(rows, 4), "decodes_a_frame: pending in slice 4", "rejects_a_frame: pending"
        )
        self.assertEqual(len(self.through(rows, 6)), 4)
        self.assertEqual(len(self.through(rows, 11)), 6)
        self.assertEqual(self.through(rows, 3), [])

    def test_ported_and_not_applicable_lines_close_a_slice(self) -> None:
        rows = self.rows(
            decodes_a_frame=("ported", "a real test"),
            rejects_a_frame=("not applicable", "the SDK does this differently"),
        )
        self.assertEqual(self.through(rows, 4), [])


class Sync(Fixture):
    def test_missing_tests_are_added_pending_with_a_slice_and_sorted(self) -> None:
        rows = self.rows(decodes_a_frame=("ported", "a real test"))
        del rows[5], rows[0]
        entries, _ = ledger.parse_ledger(text_of(rows), "ledger.tsv")
        text, added = ledger.synced(entries, self.found)
        self.assertEqual([test.name for test in added], ["TestClose", "opens_a_surface"])
        again, shape = ledger.parse_ledger(text, "ledger.tsv")
        self.assertEqual(shape, [])
        self.assertEqual([entry.key for entry in again], [test.key for test in self.found])
        by_name = {entry.test: entry for entry in again}
        self.assertEqual(
            (by_name["opens_a_surface"].slice, by_name["opens_a_surface"].status), ("6", "pending")
        )
        self.assertEqual((by_name["TestClose"].slice, by_name["TestClose"].status), ("?", "pending"))
        self.assertEqual(by_name["decodes_a_frame"].note, "a real test")


class Counts(Fixture):
    def test_counts_by_port_slice_and_status(self) -> None:
        entries, _ = ledger.parse_ledger(
            text_of(self.rows(decodes_a_frame=("ported", "a real test"))), "ledger.tsv"
        )
        rows = [line.split() for line in ledger.counts(entries).splitlines()]
        self.assertEqual(rows[0], ["port", "slice", "pending", "ported", "not", "applicable", "total"])
        self.assertIn(["rust", "4", "1", "1", "0", "2"], rows)
        self.assertEqual(rows[-1], ["all", "5", "1", "0", "6"])


if __name__ == "__main__":
    unittest.main()
