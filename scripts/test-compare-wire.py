#!/usr/bin/env python3
"""Check scripts/compare-wire.py on a made-up swift-tsp repository and a made-up copy.

Each status the comparison prints is shown for a file of its own, each way the list can be
wrong (a stale hunk, a file neither moved nor listed) is shown failing, each way a copy can
slip past (a symbolic link, a changed fixture, a converted line ending) is shown caught, and
the exit codes are shown for a good, a differing and a wrongly made call. Nothing here reads swift-tsp;
`mise run wire:test` runs this, and the gate runs that.
"""

from __future__ import annotations

import contextlib
import copy
import importlib.util
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

SCRIPT = Path(__file__).resolve().parent / "compare-wire.py"
spec = importlib.util.spec_from_file_location("compare_wire", SCRIPT)
assert spec is not None and spec.loader is not None
cw = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = cw
spec.loader.exec_module(cw)

COMMIT = "0123456789abcdef0123456789abcdef01234567"

BINARY = b"\xff\x00TSPWire\r\n"

ORIGINALS: dict[str, Any] = {
    "Sources/TSPWire/A.swift": "struct A {}\n",
    "Sources/TSPWire/B.swift": "import TSPWire\nstruct B {}\n",
    "Sources/TSPWire/C.swift": "struct C: Equatable {}\nlet one = 1\n",
    "Sources/TSPWire/D.swift": "struct D {}\nlet two = 2\n",
    "Tests/TSPWireTests/ATests.swift": "@testable import TSPWire\nfunc a() {}\n",
    "Tests/TSPWireTests/OmpTests.swift": "func readsAnOmpRecording() {}\n",
    "Tests/TSPWireTests/Fixtures/x.jsonl": "{}\n",
    "Tests/TSPWireTests/Fixtures/b.raw": BINARY,
    "Tests/TSPWireTests/Fixtures/omp-s.jsonl": "{}\n",
    "Tests/TSPWireTests/Fixtures/README.md": "# Omp's recordings\n",
}

COPIES: dict[str, Any] = {
    "Sources/TernWire/A.swift": "struct A {}\n",
    "Sources/TernWire/B.swift": "import TernWire\nstruct B {}\n",
    "Sources/TernWire/C.swift": "struct C {}\n#if compiler(>=6.4)\nextension C: Equatable {}\n#endif\nlet one = 1\n",
    "Sources/TernWire/D.swift": "struct D {}\nlet two = 3\n",
    "Tests/TernWireTests/ATests.swift": "@testable import TernWire\nfunc a() {}\n",
    "Tests/TernWireTests/Fixtures/x.jsonl": "{}\n",
    "Tests/TernWireTests/Fixtures/b.raw": BINARY,
    "Tests/TernWireTests/Fixtures/README.md": "# The package's recordings\n",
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
            {"original": "Tests/TSPWireTests", "copy": "Tests/TernWireTests"},
        ],
        "notMovedUnder": [
            {"pattern": "Tests/TSPWireTests/Fixtures/omp-*", "reason": "omp's recordings"}
        ],
        "files": {
            "Sources/TSPWire/C.swift": {"hunks": C_HUNKS},
            "Sources/TSPWire/D.swift": {
                "hunks": [{"reason": "x", "original": ["let two = 2"], "copy": ["let two = 3"]}]
            },
            "Tests/TSPWireTests/OmpTests.swift": {"notMoved": "reads an omp recording"},
            "Tests/TSPWireTests/Fixtures/README.md": {"own": "describes this package's recordings"},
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


def write(root: Path, files: dict[str, Any]) -> None:
    for name, content in files.items():
        path = root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content if isinstance(content, bytes) else content.encode("utf-8"))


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
            for status in (
                "names alone",
                "not moved",
                "same",
                "allowed",
                "differs",
                "missing",
                "skipped",
            ):
                if line.startswith(status + " "):
                    found[line[len(status) :].strip().split(":")[0]] = status
                    break
        return found

    def with_commit(self, files: dict[str, Any]) -> str:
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
                "Tests/TernWireTests/Fixtures/x.jsonl": "same",
                "Tests/TernWireTests/Fixtures/b.raw": "same",
                "Tests/TSPWireTests/Fixtures/omp-s.jsonl": "not moved",
                "Tests/TernWireTests/Fixtures/README.md": "allowed",
            },
        )
        self.assertEqual(code, 0, out)

    def test_the_summary_counts_each_status(self) -> None:
        _, out, _ = self.run_compare(config())
        self.assertIn(
            "10 files against swift-tsp "
            + self.rev[:12]
            + ": 3 same, 2 names alone, 3 allowed, 2 not moved, 0 differs, 0 missing",
            out,
        )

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
        code, out, _ = self.run_compare(config(commit=COMMIT), "--rev", self.rev)
        self.assertEqual(code, 0, out)
        self.assertIn(
            f"the wire came from {COMMIT[:12]}, not {self.rev[:12]}", out
        )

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


class WhatCannotSlipPast(Case):
    """A copy that looks like its original and is not."""

    def differing(self, name: str, needle: str = "") -> str:
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1, out)
        self.assertEqual(self.statuses(out)[name], "differs", out)
        self.assertIn(needle, out)
        return out

    def link(self, name: str, target: Path) -> None:
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        os.symlink(target, path)

    def test_a_symbolic_link_to_a_folder_with_swift_files_differs(self) -> None:
        elsewhere = self.base / "elsewhere"
        write(elsewhere, {"Evil.swift": "extension A { var evil: Int { 42 } }\n"})
        self.link("Sources/TernWire/Extra", elsewhere)
        self.differing("Sources/TernWire/Extra", "is a symbolic link")

    def test_a_relative_symbolic_link_to_a_folder_differs(self) -> None:
        write(self.root, {"Elsewhere/Evil.swift": "struct Evil {}\n"})
        self.link("Sources/TernWire/Extra", Path("../../Elsewhere"))
        self.differing("Sources/TernWire/Extra", "is a symbolic link")

    def test_a_symbolic_link_to_a_file_differs_even_with_the_originals_text(self) -> None:
        (self.root / "Sources/TernWire/A.swift").unlink()
        self.link("Sources/TernWire/A.swift", self.base / "A.swift")
        write(self.base, {"A.swift": "struct A {}\n"})
        self.differing("Sources/TernWire/A.swift", "is a symbolic link")

    def test_a_symbolic_link_for_a_whole_copy_folder_differs(self) -> None:
        real = self.base / "real"
        (self.root / "Sources/TernWire").rename(real)
        self.link("Sources/TernWire", real)
        self.differing("Sources/TernWire", "is a symbolic link")

    def test_a_symbolic_link_inside_a_fixtures_folder_differs(self) -> None:
        write(self.base, {"other.jsonl": "{}\n"})
        self.link("Tests/TernWireTests/Fixtures/linked.jsonl", self.base / "other.jsonl")
        self.differing("Tests/TernWireTests/Fixtures/linked.jsonl", "is a symbolic link")

    def test_a_changed_fixture_differs(self) -> None:
        write(self.root, {"Tests/TernWireTests/Fixtures/x.jsonl": "[]\n"})
        self.differing("Tests/TernWireTests/Fixtures/x.jsonl", "bytes")

    def test_a_binary_fixture_is_compared_as_bytes_and_never_decoded(self) -> None:
        write(self.root, {"Tests/TernWireTests/Fixtures/b.raw": b"\xfe\x00TSPWire\r\n"})
        self.differing("Tests/TernWireTests/Fixtures/b.raw", "bytes")

    def test_the_renames_are_not_applied_to_a_fixture(self) -> None:
        write(self.root, {"Tests/TernWireTests/Fixtures/b.raw": b"\xff\x00TernWire\r\n"})
        self.differing("Tests/TernWireTests/Fixtures/b.raw", "bytes")

    def test_a_copy_with_crlf_line_endings_differs(self) -> None:
        write(self.root, {"Sources/TernWire/A.swift": "struct A {}\r\n"})
        self.differing("Sources/TernWire/A.swift", "line endings only")

    def test_a_copy_with_cr_line_endings_differs(self) -> None:
        write(self.root, {"Sources/TernWire/C.swift": "struct C {}\r#if compiler(>=6.4)\r"})
        self.differing("Sources/TernWire/C.swift")

    def test_a_dot_ds_store_is_ignored_and_no_other_dotfile_is(self) -> None:
        write(self.root, {"Sources/TernWire/.DS_Store": b"\x00\x01"})
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 0, out)
        self.assertNotIn(".DS_Store", out)
        write(self.root, {"Sources/TernWire/.hidden": "x"})
        self.differing("Sources/TernWire/.hidden", "has no original")

    def test_a_source_inside_a_subfolder_of_the_repository_is_read_whole(self) -> None:
        code, out, _ = self.run_compare(config(), source=self.source / "Sources")
        self.assertEqual(code, 0, out)
        self.assertIn("10 files", out)


class WhatCannotBeRead(Case):
    def refused(self, needle: str) -> None:
        code, out, err = self.run_compare(config())
        self.assertEqual((code, out), (2, ""))
        self.assertIn(needle, err)
        self.assertNotIn("Traceback", err)

    def test_a_copy_that_is_not_utf8_exits_2_naming_it(self) -> None:
        write(self.root, {"Sources/TernWire/A.swift": b"struct A {} // \xff\n"})
        self.refused("Sources/TernWire/A.swift is not UTF-8")

    def test_an_original_that_is_not_utf8_exits_2_naming_it(self) -> None:
        rev = self.with_commit({"Sources/TSPWire/A.swift": b"struct A {} // \xff\n"})
        code, out, err = self.run_compare(config(), "--rev", rev)
        self.assertEqual((code, out), (2, ""))
        self.assertIn("Sources/TSPWire/A.swift is not UTF-8", err)

    @unittest.skipIf(os.geteuid() == 0, "root reads what mode 000 forbids")
    def test_a_copy_that_cannot_be_read_exits_2_naming_it(self) -> None:
        path = self.root / "Sources/TernWire/A.swift"
        path.chmod(0)
        self.addCleanup(path.chmod, 0o644)
        self.refused("cannot read")


class Insertions(Case):
    """A hunk that only inserts lines holds only where it says."""

    ORIGINAL = "import X\n\nstruct E {}\nlet end = 1\n"

    def setUp(self) -> None:
        super().setUp()
        self.rev = self.with_commit({"Sources/TSPWire/E.swift": self.ORIGINAL})

    def listed(self, hunk: dict[str, Any]) -> dict[str, Any]:
        data = config()
        data["files"]["Sources/TSPWire/E.swift"] = {
            "hunks": [{"reason": "inserted", "original": [], **hunk}]
        }
        return data

    def status(self, data: dict[str, Any], text: str) -> str:
        write(self.root, {"Sources/TernWire/E.swift": text})
        _, out, _ = self.run_compare(data, "--rev", self.rev)
        return self.statuses(out)["Sources/TernWire/E.swift"]

    def test_an_insertion_after_its_line_is_allowed(self) -> None:
        data = self.listed({"copy": ["// new"], "after": "struct E {}"})
        self.assertEqual(
            self.status(data, "import X\n\nstruct E {}\n// new\nlet end = 1\n"), "allowed"
        )

    def test_the_same_lines_inserted_elsewhere_differ(self) -> None:
        data = self.listed({"copy": ["// new"], "after": "struct E {}"})
        self.assertEqual(
            self.status(data, "import X\n\nstruct E {}\nlet end = 1\n// new\n"), "differs"
        )
        self.assertEqual(
            self.status(data, "// new\nimport X\n\nstruct E {}\nlet end = 1\n"), "differs"
        )

    def test_an_insertion_at_the_start_of_the_file_is_allowed_only_there(self) -> None:
        data = self.listed({"copy": ["// new"], "atStart": True})
        self.assertEqual(
            self.status(data, "// new\nimport X\n\nstruct E {}\nlet end = 1\n"), "allowed"
        )
        self.assertEqual(
            self.status(data, "import X\n// new\n\nstruct E {}\nlet end = 1\n"), "differs"
        )

    def test_a_block_that_ends_like_the_line_before_it_is_held_where_it_began(self) -> None:
        data = self.listed({"copy": ["", "// new", "struct F {}"], "after": "import X"})
        self.assertEqual(
            self.status(data, "import X\n\n// new\nstruct F {}\n\nstruct E {}\nlet end = 1\n"),
            "allowed",
        )

    def test_an_insertion_that_names_no_place_is_refused(self) -> None:
        code, out, err = self.run_compare(self.listed({"copy": ["// new"]}))
        self.assertEqual((code, out), (2, ""))
        self.assertIn("names where it goes", err)

    def test_a_hunk_with_original_lines_and_a_place_is_refused(self) -> None:
        data = config()
        data["files"]["Sources/TSPWire/D.swift"]["hunks"][0]["after"] = "struct D {}"
        code, out, err = self.run_compare(data)
        self.assertEqual((code, out), (2, ""))
        self.assertIn("names where it goes", err)


class TheListedPlaces(Case):
    def test_a_not_moved_pattern_names_the_originals_it_leaves_and_its_reason(self) -> None:
        _, out, _ = self.run_compare(config())
        self.assertIn(
            "not moved    Tests/TSPWireTests/Fixtures/omp-s.jsonl: omp's recordings", out
        )

    def test_a_not_moved_pattern_that_matches_no_original_is_stale(self) -> None:
        data = config()
        data["notMovedUnder"].append({"pattern": "Tests/TSPWireTests/Fixtures/zzz-*", "reason": "x"})
        code, out, _ = self.run_compare(data)
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Tests/TSPWireTests/Fixtures/zzz-*"], "differs")

    def test_an_original_a_pattern_names_that_has_a_copy_differs(self) -> None:
        write(self.root, {"Tests/TernWireTests/Fixtures/omp-s.jsonl": "{}\n"})
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Tests/TernWireTests/Fixtures/omp-s.jsonl"], "differs")

    def test_an_original_no_pattern_names_and_the_copy_lacks_is_missing(self) -> None:
        (self.root / "Tests/TernWireTests/Fixtures/x.jsonl").unlink()
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Tests/TSPWireTests/Fixtures/x.jsonl"], "missing")

    def test_an_own_file_that_does_not_exist_differs(self) -> None:
        (self.root / "Tests/TernWireTests/Fixtures/README.md").unlink()
        code, out, _ = self.run_compare(config())
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Tests/TSPWireTests/Fixtures/README.md"], "missing")

    def test_an_own_file_prints_its_reason(self) -> None:
        _, out, _ = self.run_compare(config())
        self.assertIn("allowed      Tests/TernWireTests/Fixtures/README.md: own: describes", out)

    def test_hunks_listed_for_a_file_that_is_not_swift_are_refused(self) -> None:
        data = config()
        data["files"]["Tests/TSPWireTests/Fixtures/x.jsonl"] = {
            "hunks": [{"reason": "x", "original": ["{}"], "copy": ["[]"]}]
        }
        code, out, err = self.run_compare(data)
        self.assertEqual((code, out), (2, ""))
        self.assertIn("compared as bytes", err)


class SkippedFolders(Case):
    def setUp(self) -> None:
        super().setUp()
        self.rev = self.with_commit(
            {
                "Tests/TSPWireTests/Resources/one.dat": "1\n",
                "Tests/TSPWireTests/Resources/deep/two.dat": "2\n",
            }
        )
        write(
            self.root,
            {
                "Tests/TernWireTests/Resources/one.dat": "changed\n",
                "Tests/TernWireTests/Resources/three.dat": "3\n",
            },
        )

    def skipping(self, **skip: str) -> dict[str, Any]:
        data = config()
        data["folders"][1]["skip"] = skip
        return data

    def test_a_skipped_folder_prints_one_line_with_its_reason_and_file_counts(self) -> None:
        code, out, _ = self.run_compare(self.skipping(Resources="plain data"), "--rev", self.rev)
        self.assertEqual(code, 0, out)
        self.assertIn(
            "skipped      Tests/TernWireTests/Resources: 2 originals, 2 copies: plain data", out
        )
        self.assertNotIn("one.dat", out)

    def test_a_skipped_file_is_not_counted_among_the_files(self) -> None:
        _, out, _ = self.run_compare(self.skipping(Resources="plain data"), "--rev", self.rev)
        self.assertIn("10 files against", out)

    def test_a_folder_that_is_not_skipped_is_compared(self) -> None:
        code, out, _ = self.run_compare(config(), "--rev", self.rev)
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Tests/TernWireTests/Resources/one.dat"], "differs")

    def refused(self, data: dict[str, Any], needle: str) -> None:
        code, out, err = self.run_compare(data, "--rev", self.rev)
        self.assertEqual((code, out), (2, ""))
        self.assertIn(needle, err)

    def test_a_skip_without_a_reason_is_refused(self) -> None:
        self.refused(self.skipping(Resources=" "), "`skip` object")

    def test_a_skip_that_holds_a_swift_original_is_refused(self) -> None:
        rev = self.with_commit({"Tests/TSPWireTests/Resources/Code.swift": "struct X {}\n"})
        code, out, err = self.run_compare(self.skipping(Resources="data"), "--rev", rev)
        self.assertEqual((code, out), (2, ""))
        self.assertIn("holds a Swift file (Tests/TSPWireTests/Resources/Code.swift) on the original", err)

    def test_a_skip_that_holds_a_swift_copy_is_refused(self) -> None:
        write(self.root, {"Tests/TernWireTests/Resources/deep/Own.swift": "struct X {}\n"})
        self.refused(self.skipping(Resources="data"), "holds a Swift file")

    def test_a_skip_that_names_no_folder_is_refused(self) -> None:
        self.refused(self.skipping(Nowhere="data"), "holds no file")

    def test_a_skip_that_names_a_file_is_refused(self) -> None:
        self.refused(self.skipping(**{"Resources/one.dat": "data"}), "a file, not a folder")

    def test_a_symbolic_link_in_a_skipped_folder_still_differs(self) -> None:
        os.symlink(self.base, self.root / "Tests/TernWireTests/Resources/link")
        code, out, _ = self.run_compare(self.skipping(Resources="data"), "--rev", self.rev)
        self.assertEqual(code, 1)
        self.assertEqual(self.statuses(out)["Tests/TernWireTests/Resources/link"], "differs")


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
        self.refused(data, "needs one of `hunks`, `notMoved` or `own`")

    def test_an_unknown_key_is_refused(self) -> None:
        self.refused(config(rename={}), "unknown keys")

    def test_a_list_that_is_not_json_exits_2(self) -> None:
        path = self.base / "bad.json"
        path.write_text("{", encoding="utf-8")
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(
            io.StringIO()
        ) as err:
            code = cw.main(["--source", str(self.source)], root=self.root, config=path)
        self.assertEqual(code, 2)
        self.assertIn("is not JSON", err.getvalue())

    def test_a_list_that_is_missing_exits_2(self) -> None:
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(
            io.StringIO()
        ) as err:
            code = cw.main(
                ["--source", str(self.source)], root=self.root, config=self.base / "none.json"
            )
        self.assertEqual(code, 2)
        self.assertIn("cannot read", err.getvalue())

    def test_the_committed_list_names_only_paths_under_its_folders(self) -> None:
        origin = cw.load_origin(cw.CONFIG)
        originals = tuple(f.original + "/" for f in origin.folders)
        copies = tuple(f.copy + "/" for f in origin.folders)
        for path in (*origin.hunks, *origin.not_moved, *origin.own):
            self.assertTrue(path.startswith(originals), path)
        for pattern, _ in origin.not_moved_under:
            self.assertTrue(pattern.startswith(originals), pattern)
        for path in origin.added:
            self.assertTrue(path.startswith(copies), path)


if __name__ == "__main__":
    unittest.main()
