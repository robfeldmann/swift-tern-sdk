#!/usr/bin/env python3
"""Check scripts/build-failures.py against made-up cases and a made-up compiler.

Each way a case can fail is shown by one change to a case that passes: a case that must fail
and builds, an error on another line, an error without the marker's words, a control that does
not build, an error on a line with no marker. A stand-in `swift` and `swiftc` on PATH, which
print what the test says they print, show the whole run: the flags the compiler is given
(a client's, from the manifest's platforms), the scratch path the SDK is built with, and the exit status. Nothing
here builds the package or reads Tests/BuildFailures/; `mise run test-scripts` runs it.
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import os
import stat
import tempfile
import unittest
from pathlib import Path
from unittest import mock

SCRIPT = Path(__file__).resolve().parent / "build-failures.py"
spec = importlib.util.spec_from_file_location("build_failures", SCRIPT)
assert spec is not None and spec.loader is not None
bf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bf)

MANIFEST = {
    "platforms": [
        {"platformName": "ios", "version": "26.0", "options": []},
        {"platformName": "macos", "version": "26.0", "options": []},
    ],
    "targets": [
        {
            "name": "TernWire",
            "settings": [{"kind": {"enableUpcomingFeature": {"_0": "Other"}}, "tool": "swift"}],
        },
        {
            "name": "TernSDK",
            "settings": [
                {"kind": {"strictMemorySafety": {}}, "tool": "swift"},
                {"kind": {"treatAllWarnings": {"_0": "error"}}, "tool": "swift"},
                {"kind": {"enableUpcomingFeature": {"_0": "ExistentialAny"}}, "tool": "swift"},
                {"kind": {"enableUpcomingFeature": {"_0": "MemberImportVisibility"}}, "tool": "swift"},
            ],
        },
    ],
}

# What the stand-in `swift` is, and the stand-in `swiftc`: each logs its arguments, and the
# compiler prints what the test saved for the case it is given.
FAKE_SWIFT = r"""#!/usr/bin/env python3
import json, os, sys
with open(os.environ["FAKE_LOG"], "a") as log:
    log.write(json.dumps(["swift", *sys.argv[1:]]) + "\n")
args = sys.argv[1:]
if args[:1] == ["build"] and "--show-bin-path" in args:
    print(os.environ["FAKE_PRODUCTS"])
elif args[:1] == ["build"]:
    if os.environ.get("FAKE_BUILD_FAILS"):
        print("error: a made-up build failure", file=sys.stderr)
        sys.exit(1)
elif args[:2] == ["package", "dump-package"]:
    print(os.environ["FAKE_MANIFEST"])
else:
    sys.exit(64)
"""
FAKE_SWIFTC = r"""#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
args = sys.argv[1:]
if args == ["--version"]:
    print("Apple Swift version 0.0.0 (a made-up compiler)")
    sys.exit(0)
with open(os.environ["FAKE_LOG"], "a") as log:
    log.write(json.dumps(["swiftc", *args]) + "\n")
case = Path(args[-1])
saved = Path(os.environ["FAKE_OUTPUTS"]) / case.stem
sys.stderr.write(saved.with_suffix(".txt").read_text().replace("{path}", str(case)))
sys.exit(int(saved.with_suffix(".exit").read_text()))
"""


def case_file(directory: Path, name: str, source: str) -> Path:
    path = directory / f"{name}.swift"
    path.write_text(source)
    return path


def error(path: Path, line: int, message: str, *notes: str, column: int = 5) -> str:
    """An error as `swiftc -diagnostic-style llvm` prints it, with notes in the SDK's source."""
    text = f"{path}:{line}:{column}: error: {message}\n    code\n    ^\n"
    for note in notes:
        text += f"/sdk/Sources/TernSDK/ElementBuilder.swift:7:22: note: {note}\n"
    return text


def compilation(output: str, exit_code: int = 1) -> object:
    return bf.Compilation(exit_code, output)


class ParseCaseTests(unittest.TestCase):
    def parse(self, source: str) -> object:
        with tempfile.TemporaryDirectory() as directory:
            return bf.parse_case(case_file(Path(directory), "a-case", source))

    def test_a_marker_is_the_trailing_comment_of_its_line(self) -> None:
        case = self.parse(
            "import TernSDK\n"
            "func page() {\n"
            "  Button(action: .cacnel)  // error: has no member 'cacnel'\n"
            "}\n"
        )
        self.assertEqual(case.name, "a-case")
        self.assertEqual(case.expectations, (bf.Expectation(3, "has no member 'cacnel'"),))
        self.assertFalse(case.is_control)

    def test_a_case_with_no_marker_is_a_control(self) -> None:
        case = self.parse("import TernSDK\n// An error: is not a marker in a sentence.\n")
        self.assertEqual(case.expectations, ())
        self.assertTrue(case.is_control)

    def test_a_case_holds_a_marker_for_each_line_that_must_fail(self) -> None:
        case = self.parse("a  //error:  one \nb\nc\t// error: two\n")
        self.assertEqual(case.expectations, (bf.Expectation(1, "one"), bf.Expectation(3, "two")))

    def test_a_marker_with_no_text_is_refused(self) -> None:
        with self.assertRaisesRegex(bf.CaseError, r"a-case.swift:1: the marker names no text"):
            self.parse("code  // error:\n")

    def test_a_marker_on_a_line_of_its_own_is_refused(self) -> None:
        with self.assertRaisesRegex(bf.CaseError, r"a-case.swift:2: a marker stands on a line"):
            self.parse("code\n  // error: where is the code?\n")

    def test_a_url_in_a_string_is_no_marker(self) -> None:
        self.assertEqual(self.parse('let url = "https://example.test/error:"\n').expectations, ())

    def test_a_marker_inside_a_string_literal_is_no_marker(self) -> None:
        for line in (
            'let text = "see // error: here"\n',
            'let text = "a \\" // error: here"\n',
        ):
            self.assertEqual(self.parse(line).expectations, (), line)

    def test_a_marker_after_a_string_literal_is_one(self) -> None:
        case = self.parse('let text = "a // b"  // error: here\n')
        self.assertEqual(case.expectations, (bf.Expectation(1, "here"),))

    def test_a_comment_that_mentions_a_marker_is_no_marker(self) -> None:
        self.assertEqual(self.parse("// A `// error: x` ends a line that must fail.\n").expectations, ())


class ParseDiagnosticsTests(unittest.TestCase):
    def test_notes_belong_to_the_error_before_them(self) -> None:
        path = Path("/cases/a.swift")
        output = (
            error(path, 4, "no exact matches", "candidate requires X", "candidate requires Y")
            + "/cases/a.swift:9:1: warning: a warning\n"
            + "/cases/a.swift:9:1: note: of the warning\n"
        )
        first, second = bf.parse_diagnostics(output)
        self.assertEqual((first.line, first.column, first.severity), (4, 5, "error"))
        self.assertEqual([note.message for note in first.notes], ["candidate requires X", "candidate requires Y"])
        self.assertEqual((second.severity, [note.message for note in second.notes]), ("warning", ["of the warning"]))

    def test_the_text_may_be_in_the_message_or_a_note(self) -> None:
        (diagnostic,) = bf.parse_diagnostics(error(Path("/c.swift"), 1, "no match", "needs Int"))
        self.assertTrue(diagnostic.holds("no match"))
        self.assertTrue(diagnostic.holds("needs Int"))
        self.assertFalse(diagnostic.holds("needs String"))


class ProblemsTests(unittest.TestCase):
    def setUp(self) -> None:
        self.directory = Path("/cases")
        self.path = self.directory / "a-case.swift"

    def case(self, *expectations: tuple[int, str]) -> object:
        return bf.Case("a-case", self.path, tuple(bf.Expectation(*entry) for entry in expectations))

    def test_an_error_on_the_marked_line_with_its_words_holds(self) -> None:
        output = error(self.path, 7, "type 'AppAction' has no member 'cacnel'")
        self.assertEqual(bf.problems(self.case((7, "has no member 'cacnel'")), compilation(output)), [])

    def test_the_words_may_be_in_a_note_of_the_error_on_the_line(self) -> None:
        output = error(self.path, 7, "no exact matches", "candidate requires that 'Int' conform")
        self.assertEqual(bf.problems(self.case((7, "'Int' conform")), compilation(output)), [])

    def test_a_case_that_must_fail_and_builds_is_a_failure(self) -> None:
        found = bf.problems(self.case((7, "has no member")), compilation("", exit_code=0))
        self.assertEqual(found, ["it built, and line 7 must fail with `has no member`"])

    def test_an_error_on_another_line_is_a_failure(self) -> None:
        output = error(self.path, 5, "type 'AppAction' has no member 'cacnel'")
        found = bf.problems(self.case((7, "has no member")), compilation(output))
        self.assertEqual(
            found,
            [
                "line 7 must fail with `has no member`, and has no error: the errors are on line 5",
                "an error on line 5, which has no marker",
            ],
        )

    def test_an_error_without_the_words_is_a_failure(self) -> None:
        output = error(self.path, 7, "cannot convert value", "candidate requires Y")
        found = bf.problems(self.case((7, "has no member")), compilation(output))
        self.assertEqual(found, ["the error on line 7 does not hold `has no member`"])

    def test_a_second_error_on_a_line_with_no_marker_is_a_failure(self) -> None:
        output = error(self.path, 7, "has no member") + error(self.path, 9, "another")
        found = bf.problems(self.case((7, "has no member")), compilation(output))
        self.assertEqual(found, ["an error on line 9, which has no marker"])

    def test_an_error_that_is_not_in_the_case_is_a_failure(self) -> None:
        output = error(self.path, 7, "has no member") + error(Path("/sdk/Page.swift"), 2, "no")
        found = bf.problems(self.case((7, "has no member")), compilation(output))
        self.assertEqual(found, ["an error outside the case, in /sdk/Page.swift:2"])

    def test_a_failed_compile_with_no_error_is_a_failure(self) -> None:
        found = bf.problems(self.case((7, "has no member")), compilation("crash\n"))
        self.assertEqual(found, ["the compiler failed without giving an error"])

    def test_a_compiler_crash_after_the_expected_error_is_a_failure(self) -> None:
        output = (
            error(self.path, 7, "has no member")
            + "Stack dump:\n0.\tProgram arguments: swiftc -c a.swift\n"
            + "error: compile command failed due to signal 11 (use -v to see invocation)\n"
        )
        found = bf.problems(self.case((7, "has no member")), compilation(output, exit_code=254))
        self.assertEqual(
            found,
            [
                "an error outside the case, with no file and line: "
                "error: compile command failed due to signal 11 (use -v to see invocation)"
            ],
        )

    def test_a_crash_alone_is_a_failure_that_names_it(self) -> None:
        output = "error: compile command failed due to signal 6 (use -v to see invocation)\n"
        found = bf.problems(self.case((7, "has no member")), compilation(output, exit_code=254))
        self.assertEqual(len(found), 2)
        self.assertIn("line 7 must fail", found[0])
        self.assertIn("signal 6", found[1])

    def test_a_failure_prints_an_error_with_no_file_and_line(self) -> None:
        case = self.case((7, "has no member"))
        given = compilation("error: compile command failed due to signal 11\n", exit_code=254)
        text = bf.describe(case, given, bf.problems(case, given), Path("/"))
        self.assertIn("    error: compile command failed due to signal 11", text)

    def test_a_warning_is_not_an_error(self) -> None:
        output = error(self.path, 7, "has no member").replace("error", "warning")
        found = bf.problems(self.case((7, "has no member")), compilation(output + "boom: x\n", 1))
        self.assertEqual(found, ["the compiler failed without giving an error"])

    def test_a_control_that_builds_holds(self) -> None:
        self.assertEqual(bf.problems(self.case(), compilation("", exit_code=0)), [])

    def test_a_control_that_does_not_build_is_a_failure(self) -> None:
        found = bf.problems(self.case(), compilation(error(self.path, 3, "an error")))
        self.assertEqual(found, ["a control, which must build, did not"])

    def test_a_failure_prints_the_case_the_line_and_the_diagnostics(self) -> None:
        case = self.case((7, "has no member 'cacnel'"))
        given = compilation(error(self.path, 5, "cannot convert", "candidate requires Y"))
        text = bf.describe(case, given, bf.problems(case, given), Path("/"))
        self.assertIn("FAIL a-case (cases/a-case.swift)", text)
        self.assertIn("expected: an error on line 7 holding `has no member 'cacnel'`", text)
        self.assertIn("    line 5:5 error: cannot convert", text)
        self.assertIn("      note (ElementBuilder.swift:7): candidate requires Y", text)


class CompilerFlagsTests(unittest.TestCase):
    def test_a_client_gets_swift_6_a_library_file_and_the_floor_of_the_package(self) -> None:
        self.assertEqual(
            bf.compiler_flags(MANIFEST, "Darwin", "arm64"),
            ["-swift-version", "6", "-parse-as-library", "-target", "arm64-apple-macosx26.0"],
        )

    def test_the_target_follows_the_machine_and_the_manifests_macos(self) -> None:
        manifest = json.loads(json.dumps(MANIFEST))
        manifest["platforms"][1]["version"] = "15.4"
        flags = bf.compiler_flags(manifest, "Darwin", "x86_64")
        self.assertEqual(flags[-2:], ["-target", "x86_64-apple-macosx15.4"])

    def test_the_settings_of_the_sdk_target_are_not_given_to_a_case(self) -> None:
        flags = bf.compiler_flags(MANIFEST, "Darwin", "arm64")
        for setting in ("-strict-memory-safety", "-warnings-as-errors", "-enable-upcoming-feature"):
            self.assertNotIn(setting, flags)

    def test_swift_6_is_stated_when_the_manifest_names_no_language_mode(self) -> None:
        self.assertNotIn("swiftLanguageVersions", MANIFEST)
        self.assertEqual(bf.compiler_flags(MANIFEST, "Linux", "x86_64")[:2], ["-swift-version", "6"])

    def test_there_is_no_target_off_a_mac(self) -> None:
        self.assertNotIn("-target", bf.compiler_flags(MANIFEST, "Linux", "x86_64"))

    def test_a_manifest_with_no_macos_platform_is_refused_on_a_mac(self) -> None:
        manifest = {"platforms": [{"platformName": "ios", "version": "26.0"}]}
        with self.assertRaisesRegex(bf.ToolchainError, "no macOS platform"):
            bf.compiler_flags(manifest, "Darwin", "arm64")


class RunTests(unittest.TestCase):
    """The whole run, with `swift` and `swiftc` that print what the test saved."""

    def setUp(self) -> None:
        self._temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self._temporary.cleanup)
        self.root = Path(self._temporary.name)
        self.cases = self.root / "cases"
        self.outputs = self.root / "outputs"
        self.products = self.root / "products"
        for folder in (self.cases, self.outputs, self.products, self.root / "bin"):
            folder.mkdir()
        (self.products / "Modules").mkdir()
        for name, source in (("swift", FAKE_SWIFT), ("swiftc", FAKE_SWIFTC)):
            tool = self.root / "bin" / name
            tool.write_text(source)
            tool.chmod(tool.stat().st_mode | stat.S_IXUSR)
        self.log = self.root / "log"
        environment = {
            "PATH": f"{self.root / 'bin'}{os.pathsep}{os.environ['PATH']}",
            "FAKE_LOG": str(self.log),
            "FAKE_OUTPUTS": str(self.outputs),
            "FAKE_PRODUCTS": str(self.products),
            "FAKE_MANIFEST": json.dumps(MANIFEST),
        }
        patcher = mock.patch.dict(os.environ, environment)
        patcher.start()
        self.addCleanup(patcher.stop)
        for name, value in (("system", "Darwin"), ("machine", "arm64")):
            fake = mock.patch.object(bf.platform, name, return_value=value)
            fake.start()
            self.addCleanup(fake.stop)

    def add(self, name: str, source: str, gives: str, exit_code: int) -> Path:
        path = case_file(self.cases, name, source)
        (self.outputs / f"{name}.txt").write_text(gives.replace(str(path), "{path}"))
        (self.outputs / f"{name}.exit").write_text(str(exit_code))
        return path

    def run_check(self, scratch: str | None = None) -> tuple[int, str]:
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            status = bf.run(self.root, self.cases, scratch, [])
        return status, out.getvalue()

    def calls(self, tool: str) -> list[list[str]]:
        entries = [json.loads(line) for line in self.log.read_text().splitlines()]
        return [entry[1:] for entry in entries if entry[0] == tool]

    def test_cases_that_hold_pass_and_the_compiler_gets_a_clients_flags(self) -> None:
        path = self.add("fails", "page(.cacnel)  // error: no member\n", "", 1)
        (self.outputs / "fails.txt").write_text(error(Path("{path}"), 1, "type has no member 'cacnel'"))
        self.add("control", "page(.cancel)\n", "", 0)
        status, output = self.run_check()
        self.assertEqual(status, 0, output)
        self.assertIn("ok   fails\n", output)
        self.assertIn("ok   control (a control)\n", output)
        self.assertIn("2 cases, 0 failed", output)
        (flags,) = [call for call in self.calls("swiftc") if call[-1] == str(path)]
        self.assertEqual(flags[:2], ["-c", "-module-name"])
        for expected in (
            ["-swift-version", "6"],
            ["-parse-as-library"],
            ["-target", "arm64-apple-macosx26.0"],
            ["-I", str(self.products)],
            ["-I", str(self.products / "Modules")],
        ):
            self.assertEqual(
                [flags[index : index + len(expected)] for index in range(len(flags))].count(expected),
                1,
                (expected, flags),
            )
        self.assertEqual(flags[-1], str(path))
        for absent in ("-warnings-as-errors", "-strict-memory-safety", "-enable-upcoming-feature"):
            self.assertNotIn(absent, flags)

    def test_a_case_that_builds_though_it_must_fail_fails_the_run(self) -> None:
        self.add("builds", "page(.cancel)  // error: no member\n", "", 0)
        status, output = self.run_check()
        self.assertEqual(status, 1)
        self.assertIn("FAIL builds (", output)
        self.assertIn("it built, and line 1 must fail with `no member`", output)
        self.assertIn("1 cases, 1 failed", output)

    def test_an_error_on_another_line_fails_the_run(self) -> None:
        path = self.cases / "moved.swift"
        self.add("moved", "a\nb(.cacnel)  // error: no member\n", error(path, 1, "no member"), 1)
        status, output = self.run_check()
        self.assertEqual(status, 1)
        self.assertIn("expected: an error on line 2 holding `no member`", output)
        self.assertIn("line 1:5 error: no member", output)
        self.assertIn("an error on line 1, which has no marker", output)

    def test_an_error_without_the_marked_words_fails_the_run(self) -> None:
        path = self.cases / "words.swift"
        self.add("words", "b(.cacnel)  // error: no member\n", error(path, 1, "cannot convert"), 1)
        status, output = self.run_check()
        self.assertEqual(status, 1)
        self.assertIn("the error on line 1 does not hold `no member`", output)

    def test_a_control_that_does_not_build_fails_the_run(self) -> None:
        path = self.cases / "control.swift"
        self.add("control", "page(.cacnel)\n", error(path, 1, "no member"), 1)
        status, output = self.run_check()
        self.assertEqual(status, 1)
        self.assertIn("a control, which must build, did not", output)
        self.assertIn("line 1:5 error: no member", output)

    def test_one_failure_among_cases_that_hold_names_only_it(self) -> None:
        self.add("fine", "page(.cancel)\n", "", 0)
        self.add("wrong", "page(.cancel)  // error: no member\n", "", 0)
        status, output = self.run_check()
        self.assertEqual(status, 1)
        self.assertIn("ok   fine (a control)", output)
        self.assertNotIn("FAIL fine", output)
        self.assertIn("FAIL wrong", output)

    def test_a_scratch_path_goes_to_every_swift_command(self) -> None:
        self.add("control", "page(.cancel)\n", "", 0)
        status, output = self.run_check(".build/swift-6.4")
        self.assertEqual(status, 0, output)
        commands = self.calls("swift")
        self.assertEqual(len(commands), 3)
        for command in commands:
            self.assertEqual(command[-2:], ["--scratch-path", ".build/swift-6.4"])

    def test_an_sdk_that_does_not_build_stops_the_run_before_any_case(self) -> None:
        self.add("control", "page(.cancel)\n", "", 0)
        with mock.patch.dict(os.environ, {"FAKE_BUILD_FAILS": "1"}):
            status, output = self.run_check()
        self.assertEqual(status, 2)
        self.assertIn("the SDK did not build", output)
        self.assertEqual(self.calls("swiftc"), [])

    def test_a_named_case_that_does_not_exist_is_an_error(self) -> None:
        self.add("control", "page(.cancel)\n", "", 0)
        out = io.StringIO()
        with contextlib.redirect_stderr(out):
            status = bf.run(self.root, self.cases, None, ["missing"])
        self.assertEqual(status, 2)
        self.assertIn("no case named missing", out.getvalue())

    def test_an_empty_folder_is_an_error_not_a_pass(self) -> None:
        out = io.StringIO()
        with contextlib.redirect_stderr(out):
            status = bf.run(self.root, self.cases, None, [])
        self.assertEqual(status, 2)
        self.assertIn("no case in", out.getvalue())


if __name__ == "__main__":
    unittest.main()
