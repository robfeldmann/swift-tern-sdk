#!/usr/bin/env python3
"""Check that a mistake at a call site is reported where it was written.

Each file of Tests/BuildFailures/ is a small Swift source that imports `TernSDK`: a page,
or part of one, that holds a mistake the SDK's types exist to catch. The line that must fail
carries a marker as its trailing comment:

    Button("Refresh", action: .cacnel)  // error: type 'AppAction' has no member 'cacnel'

The check builds each source against the SDK, with the settings the package gives the
`TernSDK` target (read from `swift package dump-package`), and fails when a source that holds
a marker builds, when an error is on a line with no marker, when a marked line has no error,
or when a marked line's errors lack the marker's text. The text is looked for in the error's
message and in the notes the compiler attaches to it. A source with no marker is a control,
which must build. A source may carry any number of markers, one to a line, and the comments
above its code say what it guards. Adding a case is adding a file; a case's name is its file's.

The compiler is the `swiftc` on PATH, next to the `swift` that builds the SDK for it. Each run
builds `TernSDK` first (a no-op after a build of the package), so the compiler that reads a
source is the one that made the SDK's modules. `--scratch-path` names the build folder of a
build that is not the default one (`mise run test-swift-6.4` uses `.build/swift-6.4`).
`mise run build-failures` runs the check with Swift 6.3 and with Swift 6.4.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CASES = ROOT / "Tests" / "BuildFailures"
TARGET = "TernSDK"

# A line's trailing `// error: <text>`; the comment is found after whitespace, so a URL in a
# string is not one.
MARKER = re.compile(r"(?:^|\s)//\s*error:(?P<text>.*)$")
DIAGNOSTIC = re.compile(
    r"^(?P<file>.+?):(?P<line>\d+):(?P<column>\d+): "
    r"(?P<severity>error|warning|note|remark): (?P<message>.*)$"
)


class CaseError(Exception):
    """A case file that is not written as a case must be."""


class ToolchainError(Exception):
    """The SDK did not build, or the manifest asks for what this script cannot repeat."""


@dataclass(frozen=True)
class Expectation:
    """A line that must fail, and the words the failure must hold."""

    line: int
    text: str


@dataclass(frozen=True)
class Case:
    """A source of `Tests/BuildFailures/`: its markers, or none for a control."""

    name: str
    path: Path
    expectations: tuple[Expectation, ...]

    @property
    def is_control(self) -> bool:
        return not self.expectations


@dataclass(frozen=True)
class Note:
    """A note the compiler attached to an error or a warning."""

    file: str
    line: int
    message: str


@dataclass
class Diagnostic:
    """An error or a warning, with its notes."""

    file: str
    line: int
    column: int
    severity: str
    message: str
    notes: list[Note] = field(default_factory=list)

    def holds(self, text: str) -> bool:
        """Whether `text` is in the message or in one of the notes."""
        return text in self.message or any(text in note.message for note in self.notes)


@dataclass(frozen=True)
class Compilation:
    """What the compiler gave for one case."""

    exit_code: int
    output: str

    @property
    def diagnostics(self) -> list[Diagnostic]:
        return parse_diagnostics(self.output)


def parse_case(path: Path) -> Case:
    """Reads the markers of `path`; the case's name is the file's."""
    expectations = []
    for number, line in enumerate(path.read_text().splitlines(), start=1):
        marker = MARKER.search(line)
        if marker is None:
            continue
        text = marker.group("text").strip()
        if not line[: marker.start()].strip():
            raise CaseError(
                f"{path.name}:{number}: a marker stands on a line of its own; it is the "
                "trailing comment of the line that must fail"
            )
        if not text:
            raise CaseError(f"{path.name}:{number}: the marker names no text")
        expectations.append(Expectation(number, text))
    return Case(path.stem, path, tuple(expectations))


def parse_diagnostics(output: str) -> list[Diagnostic]:
    """The errors and warnings of the compiler's output, each with the notes after it."""
    diagnostics: list[Diagnostic] = []
    for line in output.splitlines():
        match = DIAGNOSTIC.match(line)
        if match is None or match["severity"] == "remark":
            continue
        if match["severity"] == "note":
            if diagnostics:
                diagnostics[-1].notes.append(
                    Note(match["file"], int(match["line"]), match["message"])
                )
            continue
        diagnostics.append(
            Diagnostic(
                match["file"],
                int(match["line"]),
                int(match["column"]),
                match["severity"],
                match["message"],
            )
        )
    return diagnostics


def is_in(diagnostic: Diagnostic, case: Case) -> bool:
    """Whether the diagnostic is on a line of the case's own file."""
    return Path(diagnostic.file).resolve() == case.path.resolve()


def problems(case: Case, compilation: Compilation) -> list[str]:
    """What is wrong with the build of `case`: nothing when the case holds."""
    diagnostics = compilation.diagnostics
    errors = [diagnostic for diagnostic in diagnostics if diagnostic.severity == "error"]
    if case.is_control:
        if compilation.exit_code == 0:
            return []
        return ["a control, which must build, did not"]
    if compilation.exit_code == 0:
        return [
            f"it built, and line {expectation.line} must fail with `{expectation.text}`"
            for expectation in case.expectations
        ]
    if not errors:
        return ["the compiler failed without giving an error"]
    found: list[str] = []
    marked = {expectation.line for expectation in case.expectations}
    own = [error for error in errors if is_in(error, case)]
    for expectation in case.expectations:
        on_line = [error for error in own if error.line == expectation.line]
        if not on_line:
            lines = sorted({error.line for error in own})
            where = f"on line {', '.join(map(str, lines))}" if lines else "outside the case"
            found.append(
                f"line {expectation.line} must fail with `{expectation.text}`, "
                f"and has no error: the errors are {where}"
            )
        elif not any(error.holds(expectation.text) for error in on_line):
            found.append(
                f"the error on line {expectation.line} does not hold `{expectation.text}`"
            )
    for line in sorted({error.line for error in own if error.line not in marked}):
        found.append(f"an error on line {line}, which has no marker")
    for error in errors:
        if not is_in(error, case):
            found.append(f"an error outside the case, in {error.file}:{error.line}")
    return found


def describe(case: Case, compilation: Compilation, found: list[str], root: Path) -> str:
    """A failure as the check prints it: the case, the lines expected, and what the
    compiler gave."""
    try:
        shown = case.path.resolve().relative_to(root.resolve())
    except ValueError:
        shown = case.path
    lines = [f"FAIL {case.name} ({shown})"]
    if case.is_control:
        lines.append("  expected: no error (a control)")
    for expectation in case.expectations:
        lines.append(f"  expected: an error on line {expectation.line} holding `{expectation.text}`")
    lines.extend(f"  problem: {problem}" for problem in found)
    diagnostics = compilation.diagnostics
    lines.append(f"  the compiler gave (exit {compilation.exit_code}):")
    if not diagnostics:
        lines.append("    no diagnostic")
        raw = compilation.output.strip()
        lines.extend(f"    | {line}" for line in raw.splitlines()[-20:])
    for diagnostic in diagnostics:
        where = "" if is_in(diagnostic, case) else f"{diagnostic.file}:"
        lines.append(
            f"    {where}line {diagnostic.line}:{diagnostic.column} "
            f"{diagnostic.severity}: {diagnostic.message}"
        )
        lines.extend(
            f"      note ({Path(note.file).name}:{note.line}): {note.message}"
            for note in diagnostic.notes
        )
    return "\n".join(lines)


def compiler_flags(manifest: dict[str, object]) -> list[str]:
    """The flags SwiftPM gives `TernSDK`'s sources, from the manifest `dump-package` prints.

    A setting this cannot translate is an error rather than a flag left out, since a case
    built with other settings would prove something about another package.
    """
    targets = manifest["targets"]
    assert isinstance(targets, list)
    target = next((entry for entry in targets if entry["name"] == TARGET), None)
    if target is None:
        raise ToolchainError(f"the manifest has no target {TARGET}")
    flat: list[str] = []
    versions = manifest.get("swiftLanguageVersions") or []
    assert isinstance(versions, list)
    if len(versions) > 1:
        raise ToolchainError(f"the manifest names more than one language mode: {versions}")
    for version in versions:
        flat.extend(["-swift-version", str(version)])
    for setting in target["settings"]:
        ((kind, arguments),) = setting["kind"].items()
        if setting["tool"] != "swift" or setting.get("condition"):
            raise ToolchainError(f"cannot repeat the setting {json.dumps(setting)}")
        if kind == "strictMemorySafety":
            flat.append("-strict-memory-safety")
        elif kind == "treatAllWarnings" and arguments["_0"] == "error":
            flat.append("-warnings-as-errors")
        elif kind == "enableUpcomingFeature":
            flat.extend(["-enable-upcoming-feature", arguments["_0"]])
        elif kind == "enableExperimentalFeature":
            flat.extend(["-enable-experimental-feature", arguments["_0"]])
        elif kind == "unsafeFlags":
            flat.extend(arguments["_0"])
        else:
            raise ToolchainError(f"cannot repeat the setting {json.dumps(setting)}")
    return flat


def swift(root: Path, scratch: str | None, *arguments: str) -> subprocess.CompletedProcess[str]:
    """Runs `swift <arguments>` in the package, in the scratch folder if one is named."""
    extra = ["--scratch-path", scratch] if scratch else []
    return subprocess.run(
        ["swift", *arguments, *extra], cwd=root, text=True, capture_output=True, check=False
    )


def prepare(root: Path, scratch: str | None) -> tuple[list[str], list[str]]:
    """Builds the SDK; gives the flags and the search paths to compile a case with."""
    build = swift(root, scratch, "build", "--target", TARGET)
    if build.returncode != 0:
        raise ToolchainError(f"the SDK did not build:\n{build.stdout}{build.stderr}")
    location = swift(root, scratch, "build", "--show-bin-path")
    if location.returncode != 0:
        raise ToolchainError(f"swift build --show-bin-path failed:\n{location.stderr}")
    products = Path(location.stdout.strip())
    # SwiftPM's build system puts the modules in `Modules`, the next one beside the products.
    paths = [str(path) for path in (products, products / "Modules") if path.is_dir()]
    manifest = swift(root, scratch, "package", "dump-package")
    if manifest.returncode != 0:
        raise ToolchainError(f"swift package dump-package failed:\n{manifest.stderr}")
    flags = compiler_flags(json.loads(manifest.stdout))
    return flags, [argument for path in paths for argument in ("-I", path)]


def compile_case(
    case: Case, root: Path, flags: list[str], paths: list[str], out: Path
) -> Compilation:
    """Builds the case to an object file, as the package builds a target: not a parse alone."""
    command = [
        "swiftc",
        "-c",
        "-module-name",
        "BuildFailure",
        "-diagnostic-style",
        "llvm",
        *flags,
        *paths,
        "-o",
        str(out / f"{case.name}.o"),
        str(case.path),
    ]
    done = subprocess.run(command, cwd=root, text=True, capture_output=True, check=False)
    return Compilation(done.returncode, done.stderr + done.stdout)


def load_cases(directory: Path, names: list[str]) -> list[Case]:
    """The cases of `directory`, or the named ones, by file name."""
    cases = [parse_case(path) for path in sorted(directory.glob("*.swift"))]
    if names:
        missing = sorted(set(names) - {case.name for case in cases})
        if missing:
            raise CaseError(f"no case named {', '.join(missing)} in {directory}")
        cases = [case for case in cases if case.name in names]
    if not cases:
        raise CaseError(f"no case in {directory}")
    return cases


def run(root: Path, directory: Path, scratch: str | None, names: list[str]) -> int:
    """Builds every case; prints each result and gives the exit status."""
    try:
        cases = load_cases(directory, names)
        flags, paths = prepare(root, scratch)
    except (CaseError, ToolchainError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2
    version = subprocess.run(
        ["swiftc", "--version"], text=True, capture_output=True, check=False
    ).stdout.splitlines()
    print(version[0] if version else "swiftc: no version")
    with tempfile.TemporaryDirectory() as scratch_directory:
        out = Path(scratch_directory)
        with ThreadPoolExecutor(max_workers=os.cpu_count() or 1) as pool:
            compilations = list(
                pool.map(lambda case: compile_case(case, root, flags, paths, out), cases)
            )
    failed = 0
    for case, compilation in zip(cases, compilations):
        found = problems(case, compilation)
        if found:
            failed += 1
            print(describe(case, compilation, found, root))
        else:
            print(f"ok   {case.name}" + (" (a control)" if case.is_control else ""))
    print(f"{len(cases)} cases, {failed} failed")
    return 1 if failed else 0


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("names", nargs="*", help="cases to run, by file name without .swift")
    parser.add_argument("--scratch-path", help="the build folder of a non-default build")
    parser.add_argument("--cases", type=Path, default=CASES, help="the folder of cases")
    arguments = parser.parse_args(argv)
    return run(ROOT, arguments.cases, arguments.scratch_path, arguments.names)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
