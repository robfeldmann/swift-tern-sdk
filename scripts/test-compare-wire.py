#!/usr/bin/env python3
"""Check scripts/compare-wire.py on a made-up swift-tsp repository and a made-up copy.

Each status the comparison prints is shown for a file of its own, each way the list can be
wrong (a stale hunk, a file neither moved nor listed) is shown failing, and the exit codes
are shown for a good, a differing and a wrongly made call. Nothing here reads swift-tsp;
`mise run wire:test` runs this, and the gate runs that.
"""

from __future__ import annotations

import contextlib
import copy
import importlib.util
import io
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Any

SCRIPT = Path(__file__).resolve().parent / "compare-wire.py"
spec = importlib.util.spec_from_file_location("compare_wire", SCRIPT)
assert spec is not None and spec.loader is not None
cw = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cw)

COMMIT = "0123456789abcdef0123456789abcdef01234567"

ORIGINALS = {
    "Sources/TSPWire/A.swift": "struct A {}\n",
    "Sources/TSPWire/B.swift": "import TSPWire\nstruct B {}\n",
    "Sources/TSPWire/C.swift": "struct C: Equatable {}\nlet one = 1\n",
    "Sources/TSPWire/D.swift": "struct D {}\nlet two = 2\n",
    "Tests/TSPWireTests/ATests.swift": "@testable import TSPWire\nfunc a() {}\n",
    "Tests/TSPWireTests/OmpTests.swift": "func readsAnOmpRecording() {}\n",
    "Tests/TSPWireTests/Fixtures/x.jsonl": "{}\n",
}

COPIES = {
    "Sources/TernWire/A.swift": "struct A {}\n",
    "Sources/TernWire/B.swift": "import TernWire\nstruct B {}\n",
    "Sources/TernWire/C.swift": "struct C {}\n#if compiler(>=6.4)\nextension C: Equatable {}\n#endif\nlet one = 1\n",
    "Sources/TernWire/D.swift": "struct D {}\nlet two = 3\n",
    "Tests/TernWireTests/ATests.swift": "@testable import TernWire\nfunc a() {}\n",
    "Tests/TernWireTests/Fixtures/y.jsonl": "{ }\n",
}

C_HUNKS = [
    {
        "reason": "the conformance leaves the declaration",
        "original": ["struct C: Equatable {}"],
        "copy": ["struct C {}", "#if compiler(>=6.4)", "extension C: Equatable {}", "#endif"],
    }
]


def config(**changes: Any) -> dict[str, Any]:
    data: dict[str, Any] = {
        "commit": COMMIT,
        "renames": {"TSPWire": "TernWire"},
        "folders": [
            {"original": "Sources/TSPWire", "copy": "Sources/TernWire"},
            {
                "original": "Tests/TSPWireTests",
                "copy": "Tests/TernWireTests",
                "skip": ["Fixtures"],
            },
        ],
        "files": {
            "Sources/TSPWire/C.swift": {"hunks": C_HUNKS},
            "Sources/TSPWire/D.swift": {
                "hunks": [{"reason": "x", "original": ["let two = 2"], "copy": ["let two = 3"]}]
            },
            "Tests/TSPWireTests/OmpTests.swift": {"notMoved": "reads an omp recording"},
        },
    }
    data.update(changes)
    return copy.deepcopy(data)


def git(path: Path, *arguments: str) -> str:
    done = subprocess.run(
        [
            "git",
            "-c",
            "user.name=Test",
            "-c",
            "user.email=test@example.invalid",
            "-c",
            "commit.gpgsign=false",
            "-C",
            str(path),
            *arguments,
        ],
        capture_output=True,
        text=True,
        check=True,
        env=cw.git_environment(),
    )
    return done.stdout.strip()


def write(root: Path, files: dict[str, str]) -> None:
    for name, text in files.items():
        path = root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")


class Case(unittest.TestCase):
    def setUp(self) -> None:
        directory = tempfile.TemporaryDirectory(prefix="test-compare-wire.")
        self.addCleanup(directory.cleanup)
        self.base = Path(directory.name)
        self.source = self.base / "tsp"
        self.source.mkdir()
        git(self.source, "init", "--quiet")
        write(self.source, ORIGINALS)
        git(self.source, "add", "-A")
        git(self.source, "commit", "--quiet", "-m", "first")
        self.rev = git(self.source, "rev-parse", "HEAD")
        self.root = self.base / "sdk"
        write(self.root, COPIES)

    def run_compare(
        self,
        data: dict[str, Any] | None = None,
        *arguments: str,
        source: Path | None = None,
        lists_commit: bool = False,
    ) -> tuple[int, str, str]:
        """Runs the tool on the made-up repository, at its first commit unless the call
        names one or `lists_commit` leaves the choice to the list."""
        path = self.base / "wire-origin.json"
        path.write_text(json.dumps(data or config()), encoding="utf-8")
        if "--rev" not in arguments and not lists_commit:
            arguments = ("--rev", self.rev, *arguments)
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            try:
                code = cw.main(
                    ["--source", str(source or self.source), *arguments],
                    root=self.root,
                    config=path,
                )
            except SystemExit as error:
                code = int(error.code)
        return code, out.getvalue(), err.getvalue()

    def statuses(self, output: str) -> dict[str, str]:
        found = {}
        for line in output.splitlines():
            for status in ("names alone", "not moved", "same", "allowed", "differs", "missing"):
                if line.startswith(status + " "):
                    found[line[len(status) :].strip().split(":")[0]] = status
                    break
        return found

    def with_commit(self, files: dict[str, str]) -> str:
        write(self.source, files)
        git(self.source, "add", "-A")
        git(self.source, "commit", "--quiet", "-m", "second")
        return git(self.source, "rev-parse", "HEAD")


class Statuses(Case):
    def test_each_file_has_the_status_its_difference_earns(self) -> None:
        code, out, _ = self.run_compare(config())
        self.assertEqual(
            self.statuses(out),
            {
                "Sources/TernWire/A.swift": "same",
                "Sources/TernWire/B.swift": "names alone",
                "Sources/TernWire/C.swift": "allowed",
                "Sources/TernWire/D.swift": "allowed",
                "Tests/TernWireTests/ATests.swift": "names alone",
                "Tests/TSPWireTests/OmpTests.swift": "not moved",
            },
        )
        self.assertEqual(code, 0, out)

    def test_the_summary_counts_each_status(self) -> None:
        _, out, _ = self.run_compare(config())
        self.assertIn(
            "6 files against swift-tsp "
            + self.rev[:12]
            + ": 1 same, 2 names alone, 2 allowed, 1 not moved, 0 differs, 0 missing",
            out,
        )

    def test_files_of_the_skipped_folder_are_neither_originals_nor_copies(self) -> None:
        _, out, _ = self.run_compare(config())
        self.assertNotIn("Fixtures", out)

    def test_a_change_beyond_the_list_differs_with_a_diff_and_exits_1(self) -> None:
        write(self.root, {"Sources/TernWire/B.swift": "import TernWire\nstruct B { var x = 1 }\n"})
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Sources/TernWire/B.swift"], "differs")
        self.assertIn("-struct B {}", out)
        self.assertIn("+struct B { var x = 1 }", out)

    def test_a_change_next_to_an_allowed_hunk_differs(self) -> None:
        write(
            self.root,
            {"Sources/TernWire/D.swift": "struct D {}\nlet two = 3\nlet extra = 4\n"},
        )
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Sources/TernWire/D.swift"], "differs")

    def test_a_different_allowed_change_in_the_same_place_differs(self) -> None:
        write(self.root, {"Sources/TernWire/D.swift": "struct D {}\nlet two = 4\n"})
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Sources/TernWire/D.swift"], "differs")

    def test_a_missing_final_newline_differs(self) -> None:
        write(self.root, {"Sources/TernWire/A.swift": "struct A {}"})
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Sources/TernWire/A.swift"], "differs")

    def test_an_original_the_rename_did_not_reach_differs(self) -> None:
        write(self.root, {"Sources/TernWire/B.swift": "import TSPWire\nstruct B {}\n"})
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Sources/TernWire/B.swift"], "differs")


class TheListIsHeldToo(Case):
    def test_an_original_with_no_copy_and_no_line_is_missing(self) -> None:
        data = config()
        del data["files"]["Tests/TSPWireTests/OmpTests.swift"]
        code, out, _ = self.run_compare(data)
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Tests/TSPWireTests/OmpTests.swift"], "missing")

    def test_a_not_moved_line_prints_its_reason(self) -> None:
        _, out, _ = self.run_compare(config())
        self.assertIn("not moved    Tests/TSPWireTests/OmpTests.swift: reads an omp recording", out)

    def test_a_not_moved_original_that_has_a_copy_differs(self) -> None:
        write(self.root, {"Tests/TernWireTests/OmpTests.swift": "func readsAnOmpRecording() {}\n"})
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Tests/TernWireTests/OmpTests.swift"], "differs")

    def test_hunks_listed_for_a_copy_that_no_longer_differs_are_stale(self) -> None:
        write(self.root, {"Sources/TernWire/D.swift": "struct D {}\nlet two = 2\n"})
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Sources/TernWire/D.swift"], "differs")
        self.assertIn("lists hunks but only the names differ", out)

    def test_a_listed_hunk_beside_a_changed_one_is_stale(self) -> None:
        data = config()
        data["files"]["Sources/TSPWire/D.swift"]["hunks"].append(
            {"reason": "gone", "original": ["let nine = 9"], "copy": ["let nine = 10"]}
        )
        code, out, _ = self.run_compare(data)
        self.assertEqual(code, 1)
        self.assertIn("lists a hunk that no longer applies: gone", out)

    def test_a_listed_file_that_is_no_original_differs(self) -> None:
        data = config()
        data["files"]["Sources/TSPWire/Gone.swift"] = {"notMoved": "was removed"}
        code, out, _ = self.run_compare(data)
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Sources/TSPWire/Gone.swift"], "differs")

    def test_a_copy_with_no_original_differs_unless_added(self) -> None:
        write(self.root, {"Sources/TernWire/Own.swift": "struct Own {}\n"})
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Sources/TernWire/Own.swift"], "differs")
        code, out, _ = self.run_compare(
            config(added={"Sources/TernWire/Own.swift": "the package's own"})
        )
        self.assertEqual(code, 0, out)
        self.assertEqual(self.statuses(out)["Sources/TernWire/Own.swift"], "allowed")

    def test_an_added_file_that_does_not_exist_differs(self) -> None:
        code, out, _ = self.run_compare(config(added={"Sources/TernWire/Own.swift": "own"}))
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Sources/TernWire/Own.swift"], "differs")

    def test_a_copy_folder_that_is_missing_leaves_every_original_missing(self) -> None:
        for path in (self.root / "Sources" / "TernWire").iterdir():
            path.unlink()
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Sources/TSPWire/A.swift"], "missing")


class TheCall(Case):
    def test_the_revision_names_the_original_it_reads(self) -> None:
        second = self.with_commit({"Sources/TSPWire/A.swift": "struct A { var x = 1 }\n"})
        code, out, _ = self.run_compare(config(), "--rev", self.rev)
        self.assertEqual(code, 0, out)
        self.assertEqual(self.statuses(out)["Sources/TernWire/A.swift"], "same")
        code, out, _ = self.run_compare(config(), "--rev", second)
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Sources/TernWire/A.swift"], "differs")

    def test_without_a_revision_the_lists_commit_is_read(self) -> None:
        self.with_commit({"Sources/TSPWire/A.swift": "struct A { var x = 1 }\n"})
        code, out, _ = self.run_compare(config(commit=self.rev), lists_commit=True)
        self.assertEqual(code, 0, out)
        self.assertNotIn("the wire came from", out)

    def test_a_revision_other_than_the_lists_is_said(self) -> None:
        _, out, _ = self.run_compare(config(commit=self.rev[:-1] + "0"), "--rev", self.rev)
        self.assertIn("the wire came from", out)

    def test_the_working_tree_is_never_read(self) -> None:
        write(self.source, {"Sources/TSPWire/A.swift": "struct Edited {}\n"})
        code, out, _ = self.run_compare(config(), "--rev", self.rev)
        self.assertEqual(code, 0, out)

    def test_a_bare_git_directory_is_a_source(self) -> None:
        bare = self.base / "bare.git"
        git(self.base, "clone", "--quiet", "--bare", str(self.source), str(bare))
        code, out, _ = self.run_compare(config(), "--rev", self.rev, source=bare)
        self.assertEqual(code, 0, out)

    def test_a_revision_the_source_lacks_exits_2(self) -> None:
        code, out, err = self.run_compare(config(), "--rev", "f" * 40)
        self.assertEqual((code, out), (2, ""))
        self.assertIn("is not a commit", err)

    def test_a_source_that_is_no_repository_exits_2(self) -> None:
        empty = self.base / "empty"
        empty.mkdir()
        code, _, err = self.run_compare(config(), source=empty)
        self.assertEqual(code, 2)
        self.assertIn("is not a commit", err)

    def test_a_source_that_is_no_folder_exits_2(self) -> None:
        code, _, err = self.run_compare(config(), source=self.base / "nowhere")
        self.assertEqual(code, 2)
        self.assertIn("is not a folder", err)

    def test_no_source_exits_2(self) -> None:
        path = self.base / "wire-origin.json"
        path.write_text(json.dumps(config()), encoding="utf-8")
        with contextlib.redirect_stderr(io.StringIO()):
            with self.assertRaises(SystemExit) as stop:
                cw.main([], root=self.root, config=path)
        self.assertEqual(stop.exception.code, 2)


class TheListsShape(Case):
    def refused(self, data: Any, needle: str) -> None:
        code, out, err = self.run_compare(data)
        self.assertEqual((code, out), (2, ""))
        self.assertIn(needle, err)

    def test_a_commit_that_is_not_a_full_hash_is_refused(self) -> None:
        self.refused(config(commit="c32b76a"), "`commit` is not a full commit hash")

    def test_a_hunk_with_no_reason_is_refused(self) -> None:
        data = config()
        data["files"]["Sources/TSPWire/C.swift"]["hunks"][0]["reason"] = " "
        self.refused(data, "needs a `reason`")

    def test_a_not_moved_line_with_no_reason_is_refused(self) -> None:
        data = config()
        data["files"]["Tests/TSPWireTests/OmpTests.swift"] = {"notMoved": ""}
        self.refused(data, "needs a reason")

    def test_a_file_that_is_both_moved_and_not_is_refused(self) -> None:
        data = config()
        data["files"]["Sources/TSPWire/C.swift"]["notMoved"] = "why"
        self.refused(data, "needs `hunks` or `notMoved`, not both")

    def test_an_unknown_key_is_refused(self) -> None:
        self.refused(config(rename={}), "unknown keys")

    def test_a_list_that_is_not_json_exits_2(self) -> None:
        path = self.base / "bad.json"
        path.write_text("{", encoding="utf-8")
        with self.assertRaisesRegex(cw.Usage, "is not JSON"):
            cw.load_origin(path)

    def test_the_committed_list_is_well_formed(self) -> None:
        origin = cw.load_origin(cw.CONFIG)
        self.assertEqual(origin.renames, (("TSPWire", "TernWire"),))
        self.assertTrue(origin.hunks)
        self.assertTrue(all(h.reason for hunks in origin.hunks.values() for h in hunks))


if __name__ == "__main__":
    unittest.main()
