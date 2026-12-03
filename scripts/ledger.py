#!/usr/bin/env python3
"""Check that every test the ports hold is a Swift test of this package or a line saying why not.

Stencil's SDKs hold tests of their own: the Rust SDK's `#[test]` functions, the Python SDK's
regression file and the Go SDK's regression file. Tests/ledger.tsv has one line for each, with
the slice of the SDK's plan that ports it and a status: `pending`, `ported` (the note is the
Swift test's name, as written between backticks) or `not applicable` (the note is the reason).
The tests are read from an export of the commit scripts/config/tern-sdk.json pins, made as
scripts/oracles.py makes it. The check fails, naming each offender, when a port's test has no
line, a line names a test the port does not have, a `ported` line names a Swift test no file of
Tests/ declares, a `not applicable` line has no reason, or a Rust test's slice differs from the
table here. `--through N` also fails while a line of a slice up to N is `pending`. `--sync`
adds a `pending` line for each test that has none. Each run prints the counts.
"""

from __future__ import annotations

import argparse
import ast
import re
import sys
import tempfile
from collections import Counter
from dataclasses import dataclass
from pathlib import Path

import oracles

ROOT = oracles.ROOT
LEDGER = ROOT / "Tests" / "ledger.tsv"
TESTS = ROOT / "Tests"

HEADER = ["port", "file", "test", "slice", "status", "note"]
STATUSES = ["pending", "ported", "not applicable"]
UNSET = "?"
MINIMUM_WORDS_OF_REASON = 3

# The slice of the SDK's plan that ports the tests of a Rust file: a file, or a folder when
# the path ends in a slash.
RUST_SLICES = {
    "rust/src/wire.rs": 4,
    "rust/src/input.rs": 4,
    "rust/src/reconcile.rs": 5,
    "rust/src/session.rs": 6,
    "rust/tests/session.rs": 6,
    "rust/src/ui/": 9,
    "rust/src/keys.rs": 10,
    "rust/src/term.rs": 10,
    "rust/src/record.rs": 10,
    "rust/src/plain.rs": 11,
    "rust/src/helpers.rs": 11,
}
# The slices a Python or Go regression test may be read to exercise.
SLICES = {4, 5, 6, 9, 10, 11}

PYTHON_FILE = "python/tests/test_regressions.py"
GO_FILE = "go/tern/session_regression_test.go"

RUST_TEST = re.compile(
    r"^[ \t]*#\[test\]\s*(?:(?:#\[[^\]]*\]|//[^\n]*)\s*)*"
    r"(?:pub(?:\([^)]*\))?\s+)?(?:async\s+)?(?:unsafe\s+)?fn\s+(\w+)",
    re.MULTILINE,
)
GO_TEST = re.compile(r"^func (Test\w*)\(\w+ \*testing\.T\)", re.MULTILINE)


@dataclass(frozen=True)
class PortTest:
    port: str
    file: str
    name: str

    @property
    def key(self) -> tuple[str, str, str]:
        return (self.port, self.file, self.name)


@dataclass(frozen=True)
class Entry:
    number: int
    port: str
    file: str
    test: str
    slice: str
    status: str
    note: str

    @property
    def key(self) -> tuple[str, str, str]:
        return (self.port, self.file, self.test)

    def line(self) -> str:
        return "\t".join([self.port, self.file, self.test, self.slice, self.status, self.note])


def rust_slice(file: str) -> int | None:
    for path, slice_ in RUST_SLICES.items():
        if file == path or (path.endswith("/") and file.startswith(path)):
            return slice_
    return None


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as error:
        raise oracles.Failure(f"cannot read {path.name} of the SDK export: {error}")


def rust_tests(sdk: Path) -> list[PortTest]:
    files = sorted([*(sdk / "rust" / "src").rglob("*.rs"), sdk / "rust" / "tests" / "session.rs"])
    found = []
    for path in files:
        relative = path.relative_to(sdk).as_posix()
        found += [PortTest("rust", relative, m.group(1)) for m in RUST_TEST.finditer(read_text(path))]
    return found


def python_tests(sdk: Path) -> list[PortTest]:
    path = sdk / PYTHON_FILE
    try:
        tree = ast.parse(read_text(path))
    except SyntaxError as error:
        raise oracles.Failure(f"{PYTHON_FILE} of the SDK export does not parse: {error}")
    found = []
    for node in tree.body:
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)) and node.name.startswith("test"):
            found.append(PortTest("python", PYTHON_FILE, node.name))
        elif isinstance(node, ast.ClassDef) and node.name.startswith("Test"):
            for member in node.body:
                if isinstance(member, (ast.FunctionDef, ast.AsyncFunctionDef)):
                    if member.name.startswith("test"):
                        found.append(PortTest("python", PYTHON_FILE, f"{node.name}.{member.name}"))
    return found


def go_tests(sdk: Path) -> list[PortTest]:
    return [PortTest("go", GO_FILE, m.group(1)) for m in GO_TEST.finditer(read_text(sdk / GO_FILE))]


def port_tests(sdk: Path) -> list[PortTest]:
    """Every test the ports hold, by port, file and name; a name two tests of a file share
    cannot be told apart in the ledger, so it is a failure of the harness."""
    found = sorted(
        [*go_tests(sdk), *python_tests(sdk), *rust_tests(sdk)], key=lambda test: test.key
    )
    names = Counter(test.key for test in found)
    for key, count in names.items():
        if count > 1:
            raise oracles.Failure(f"{key[0]} {key[1]} holds {count} tests named {key[2]}")
    return found


def mask_comments(source: str) -> str:
    """The source with each comment and each string literal blanked, so `@Test` in either is
    not one and a `//` in a string does not start a comment."""
    out = []
    i, n = 0, len(source)
    while i < n:
        if source.startswith("//", i):
            j = source.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i))
            i = j
        elif source.startswith("/*", i):
            depth, j = 1, i + 2
            while j < n and depth:
                if source.startswith("/*", j):
                    depth, j = depth + 1, j + 2
                elif source.startswith("*/", j):
                    depth, j = depth - 1, j + 2
                else:
                    j += 1
            out.append(re.sub(r"[^\n]", " ", source[i:j]))
            i = j
        elif source[i] == '"':
            j = end_of_string(source, i)
            out.append(re.sub(r"[^\n]", " ", source[i:j]))
            i = j
        else:
            out.append(source[i])
            i += 1
    return "".join(out)


def end_of_string(text: str, start: int) -> int:
    """The index after the string literal that begins at `start`."""
    multiline = text.startswith('"""', start)
    quote = '"""' if multiline else '"'
    i = start + len(quote)
    while i < len(text):
        if text[i] == "\\":
            i += 2
        elif text.startswith(quote, i):
            return i + len(quote)
        elif text[i] == "\n" and not multiline:
            return i
        else:
            i += 1
    return len(text)


def end_of_group(text: str, start: int) -> int:
    """The index after the parenthesised group that begins at `start`, in masked text."""
    depth, i = 0, start
    while i < len(text):
        depth += {"(": 1, ")": -1}.get(text[i], 0)
        i += 1
        if depth == 0:
            return i
    return len(text)


SWIFT_WORD = re.compile(r"@?[A-Za-z_]\w*")
SWIFT_TEST_NAME = re.compile(r"\s*`([^`\n]+)`\s*[(<]")


def declared_tests(source: str) -> set[str]:
    """The names of the functions declared as ``func `name`()`` after `@Test`, with or
    without arguments, other attributes and modifiers in between."""
    text = mask_comments(source)
    names = set()
    for found in re.finditer(r"@Test\b", text):
        i = found.end()
        while True:
            while i < len(text) and text[i].isspace():
                i += 1
            if i < len(text) and text[i] == "(":
                i = end_of_group(text, i)
                continue
            word = SWIFT_WORD.match(text, i)
            if word is None:
                break
            i = word.end()
            if word.group() == "func":
                name = SWIFT_TEST_NAME.match(text, i)
                if name is not None:
                    names.add(name.group(1))
                break
    return names


def swift_tests(tests: Path) -> set[str]:
    names: set[str] = set()
    for path in sorted(tests.rglob("*.swift")):
        names |= declared_tests(path.read_text(encoding="utf-8"))
    return names


def parse_ledger(text: str, name: str) -> tuple[list[Entry], list[str]]:
    """The ledger's lines, and what is wrong with their shape; a file with no header or no
    final newline has no lines worth reading and gives none."""
    lines = text.split("\n")
    if lines[-1] == "":
        lines.pop()
    else:
        return [], [f"{name}: does not end in a newline"]
    if not lines or lines[0].split("\t") != HEADER:
        return [], [f"{name}:1: the first line must be the header {'<TAB>'.join(HEADER)}"]
    entries, problems = [], []
    for number, line in enumerate(lines[1:], 2):
        fields = line.split("\t")
        if len(fields) != len(HEADER):
            problems.append(f"{name}:{number}: has {len(fields)} columns, not {len(HEADER)}")
            continue
        entries.append(Entry(number, *fields))
    return entries, problems


def check(
    entries: list[Entry], found: list[PortTest], swift: set[str], name: str = "Tests/ledger.tsv"
) -> list[str]:
    """What is wrong with the ledger, one line for each offender."""
    problems = []
    held = {test.key for test in found}
    listed: dict[tuple[str, str, str], Entry] = {}
    for entry in entries:
        where = f"{name}:{entry.number}: {entry.port} {entry.file} {entry.test}"
        if entry.key in listed:
            problems.append(f"{where}: listed twice (also on line {listed[entry.key].number})")
        listed[entry.key] = entry
        if entry.key not in held:
            problems.append(f"{where}: the port has no such test")
        if entry.status not in STATUSES:
            problems.append(f"{where}: status `{entry.status}` is none of {', '.join(STATUSES)}")
        elif entry.status == "pending" and entry.note:
            problems.append(f"{where}: a pending line has no note")
        elif entry.status == "ported" and entry.note not in swift:
            problems.append(
                f"{where}: no file of Tests/ declares a test named `{entry.note}` "
                "(the name as written between the backticks)"
            )
        elif entry.status == "not applicable" and (
            len(entry.note.split()) < MINIMUM_WORDS_OF_REASON
        ):
            problems.append(
                f"{where}: `not applicable` needs a reason of at least "
                f"{MINIMUM_WORDS_OF_REASON} words"
            )
        if entry.port == "rust":
            expected = rust_slice(entry.file)
            if expected is None:
                problems.append(f"{where}: the slice table holds no slice for {entry.file}")
            elif entry.slice != str(expected):
                problems.append(f"{where}: slice {entry.slice}, but the table says {expected}")
        elif entry.slice == UNSET:
            problems.append(f"{where}: slice not set; read the test's body for the layer it exercises")
        elif not entry.slice.isdigit() or int(entry.slice) not in SLICES:
            problems.append(f"{where}: slice `{entry.slice}` is none of {sorted(SLICES)}")
    order = [entry.key for entry in entries]
    for before, entry in zip(order, entries[1:]):
        if entry.key < before:
            problems.append(
                f"{name}:{entry.number}: {entry.port} {entry.file} {entry.test}: "
                "out of order (lines are sorted by port, file, then name)"
            )
    for test in found:
        if test.key not in listed:
            problems.append(f"{name}: {test.port} {test.file} {test.name}: no ledger line")
    return problems


def through(entries: list[Entry], limit: int, name: str = "Tests/ledger.tsv") -> list[str]:
    """The lines of slices up to `limit` still `pending`."""
    return [
        f"{name}:{entry.number}: {entry.port} {entry.file} {entry.test}: "
        f"pending in slice {entry.slice}, which is through {limit}"
        for entry in entries
        if entry.status == "pending" and entry.slice.isdigit() and int(entry.slice) <= limit
    ]


def counts(entries: list[Entry]) -> str:
    """A table of how many lines each port and slice holds in each status."""
    rows: dict[tuple[str, str], Counter[str]] = {}
    for entry in entries:
        rows.setdefault((entry.port, entry.slice), Counter())[entry.status] += 1

    def order(key: tuple[str, str]) -> tuple[str, int, str]:
        return (key[0], int(key[1]) if key[1].isdigit() else 1 << 30, key[1])

    table = [["port", "slice", *STATUSES, "total"]]
    total: Counter[str] = Counter()
    for key in sorted(rows, key=order):
        row = rows[key]
        total += row
        table.append([key[0], key[1], *(str(row[s]) for s in STATUSES), str(sum(row.values()))])
    table.append(["all", "", *(str(total[s]) for s in STATUSES), str(sum(total.values()))])
    widths = [max(len(row[i]) for row in table) for i in range(len(table[0]))]
    return "\n".join(
        "  ".join(cell.ljust(width) if i < 2 else cell.rjust(width)
                  for i, (cell, width) in enumerate(zip(row, widths)))
        for row in table
    )


def synced(entries: list[Entry], found: list[PortTest]) -> tuple[str, list[PortTest]]:
    """The ledger's text with a `pending` line added for each test that has none, sorted, and
    the tests added. A Rust test gets its file's slice; another port's test gets `?`, to be
    set by reading its body."""
    listed = {entry.key for entry in entries}
    added = [test for test in found if test.key not in listed]
    rows = [entry.line() for entry in entries]
    for test in added:
        slice_ = rust_slice(test.file) if test.port == "rust" else None
        rows.append("\t".join([test.port, test.file, test.name, str(slice_ or UNSET), "pending", ""]))
    rows.sort(key=lambda row: tuple(row.split("\t")[:3]))
    return "\n".join(["\t".join(HEADER), *rows]) + "\n", added


def sdk_export(into: Path) -> str:
    """Export the pinned commit into `into` from the store oracles.py keeps (the first run on
    a machine fetches it; none after needs the network). Returns the commit."""
    repository, commit = oracles.read_pin()
    store = ROOT / ".tools" / "tern-sdk" / f"{commit}.git"
    if store.exists():
        oracles.verify(store, commit)
    else:
        oracles.fetch(repository, commit, store)
    oracles.export(store, commit, into)
    return commit


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument(
        "--through",
        type=int,
        metavar="N",
        help="also fail while a line of a slice up to N is pending",
    )
    parser.add_argument(
        "--sync", action="store_true", help="add a pending line for each test that has none"
    )
    arguments = parser.parse_args()
    try:
        with tempfile.TemporaryDirectory(prefix="ledger.") as name:
            sdk = Path(name) / "sdk"
            commit = sdk_export(sdk)
            found = port_tests(sdk)
        swift = swift_tests(TESTS)
        try:
            text = LEDGER.read_text(encoding="utf-8")
        except FileNotFoundError:
            if not arguments.sync:
                raise oracles.Failure(f"{oracles.shown(LEDGER)} is missing; `--sync` writes it")
            text = "\t".join(HEADER) + "\n"
        shown = str(oracles.shown(LEDGER))
        entries, problems = parse_ledger(text, shown)
        if problems and not entries:
            for problem in problems:
                print(f"ledger: {problem}", file=sys.stderr)
            return 1
        if arguments.sync:
            if problems:
                raise oracles.Failure("\n".join(problems) + "\nfix these before `--sync`")
            text, added = synced(entries, found)
            LEDGER.write_text(text, encoding="utf-8")
            entries, problems = parse_ledger(text, shown)
            print(f"ledger: added {len(added)} pending lines to {shown}")
        problems += check(entries, found, swift, shown)
        if arguments.through is not None:
            problems += through(entries, arguments.through, shown)
        print(f"ledger: the tests of the SDKs at {commit[:12]}, {len(found)} in all")
        print(counts(entries))
        for problem in problems:
            print(f"ledger: {problem}", file=sys.stderr)
        return 1 if problems else 0
    except oracles.Failure as error:
        print(f"ledger: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
