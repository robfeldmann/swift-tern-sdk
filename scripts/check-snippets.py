#!/usr/bin/env python3
"""Check that the Swift code the repository shows a reader is code that is compiled.

A shown block is a fenced code block whose info string's first word is `swift`, in a
Markdown file or in a Swift file's `///` documentation comment. The last line before its
opening fence that is not blank must be one of two HTML comments, which render nowhere on
GitHub, in DocC or in Xcode:

    <!-- snippet: Snippets/landing-page.swift#program -->
    <!-- not compiled: the API before 0.6.0, which no longer builds -->

The first names a slice of a Swift file under one of COMPILED, whose code the block must
show line for line; the second says why the block is compiled nowhere, and the reason may
not be empty. A slice is marked in its file as Swift's snippets mark one (SE-0356):
`// snippet.<id>` starts it, the next `// snippet.<id>` or `// snippet.end` or the end of
the file ends it, and `// snippet.hide` and `// snippet.show` leave the lines between them
out. The marker lines are never shown, the blank lines at either end are dropped, and the
indentation every remaining line has is removed. A slice that no block shows fails too, so
a marker cannot outlive its page.

The check compares text alone: the builds and tests that compile the files of COMPILED
(`swift build`, `swift test`, `mise run build-failures` for `Tests/BuildFailures/`) prove
the slice builds. `--fix` writes each slice over the block that shows it, which is how a
change to compiled code reaches the pages. `hk check` runs it as the step `snippets`.
"""

from __future__ import annotations

import argparse
import difflib
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
# The folders whose Swift files a build of the gate compiles: the targets, the examples,
# the snippets and the pages that must not build.
COMPILED = ("Examples/", "Snippets/", "Sources/", "Tests/")

FENCE = re.compile(r"^(?P<indent> {0,3})(?P<fence>`{3,}|~{3,})(?P<info>[^`]*)$")
SNIPPET = re.compile(r"^<!-- snippet: (?P<path>[^#\s]+)#(?P<slice>[A-Za-z0-9_-]+) -->$")
NOT_COMPILED = re.compile(r"^<!-- not compiled:(?P<reason>.*)-->$")
MARKER = re.compile(r"^\s*// snippet\.(?P<id>[A-Za-z0-9_-]+)\s*$")
DOC_COMMENT = re.compile(r"^(?P<prefix>\s*///)(?P<rest>.*)$")
RESERVED = {"end", "hide", "show"}


class SliceError(Exception):
    """A slice that cannot be read: a missing file or id, or markers out of order."""


@dataclass(frozen=True)
class Block:
    """A shown `swift` block: where it is, what precedes it and the lines it shows."""

    path: str
    # The 1-based line of the opening fence, and the 0-based lines of the body.
    line: int
    body: range
    lines: tuple[str, ...]
    marker: str | None
    # The `///` and its indentation, for a block in a documentation comment.
    doc_prefix: str | None = None


def markdown_lines(text: str) -> list[tuple[str, str | None]]:
    """Each line of a Markdown file, with no prefix."""
    return [(line, None) for line in text.split("\n")]


def doc_comment_lines(text: str) -> list[tuple[str, str | None]]:
    """Each line of a Swift file: a documentation comment's without its `///` and the one
    space after it, with the prefix beside it; any other line as `None`, which ends a
    comment's Markdown."""
    lines: list[tuple[str, str | None]] = []
    for line in text.split("\n"):
        match = DOC_COMMENT.match(line)
        if match is None:
            lines.append((line, ""))
            continue
        rest = match["rest"]
        lines.append((rest[1:] if rest.startswith(" ") else rest, match["prefix"]))
    return lines


def blocks(path: str, text: str) -> list[Block]:
    """The `swift` blocks of a file: Markdown's own, or a Swift file's comments'."""
    swift = path.endswith(".swift")
    lines = doc_comment_lines(text) if swift else markdown_lines(text)
    found: list[Block] = []
    index = 0
    while index < len(lines):
        line, prefix = lines[index]
        if swift and not prefix:
            index += 1
            continue
        opening = FENCE.match(line)
        if opening is None:
            index += 1
            continue
        fence = opening["fence"]
        end = index + 1
        while end < len(lines):
            closing_line, closing_prefix = lines[end]
            if swift and closing_prefix != prefix:
                break
            closing = FENCE.match(closing_line)
            if closing and closing["fence"][0] == fence[0] and len(closing["fence"]) >= len(fence):
                if not closing["info"].strip():
                    break
            end += 1
        info = opening["info"].split()
        if info and info[0] == "swift":
            indent = len(opening["indent"])
            body = [strip_indent(text_line, indent) for text_line, _ in lines[index + 1 : end]]
            found.append(
                Block(
                    path,
                    index + 1,
                    range(index + 1, end),
                    tuple(body),
                    marker_before(lines, index, prefix if swift else None),
                    prefix if swift else None,
                )
            )
        index = end + 1
    return found


def strip_indent(line: str, indent: int) -> str:
    """A body line without as much of the fence's indentation as it has."""
    removable = len(line) - len(line.lstrip(" "))
    return line[min(indent, removable) :]


def marker_before(lines: list[tuple[str, str | None]], index: int, prefix: str | None) -> str | None:
    """The last line before the fence at `index` that is not blank, in the same comment."""
    before = index - 1
    while before >= 0:
        line, line_prefix = lines[before]
        if prefix is not None and line_prefix != prefix:
            return None
        if line.strip():
            return line.strip()
        before -= 1
    return None


def slices(text: str) -> dict[str, list[str]]:
    """The slices of a Swift file by id, each its shown lines with the common indentation
    removed."""
    found: dict[str, list[str]] = {}
    current: str | None = None
    hidden = False
    for number, line in enumerate(text.split("\n"), start=1):
        match = MARKER.match(line)
        if match is None:
            if current is not None and not hidden:
                found[current].append(line)
            continue
        name = match["id"]
        if name == "hide" or name == "show":
            if current is None:
                raise SliceError(f"line {number}: `// snippet.{name}` outside a slice")
            if hidden == (name == "hide"):
                raise SliceError(f"line {number}: `// snippet.{name}` twice in a row")
            hidden = name == "hide"
            continue
        if hidden:
            raise SliceError(f"line {number}: the slice `{current}` ends hidden")
        if name == "end":
            if current is None:
                raise SliceError(f"line {number}: `// snippet.end` outside a slice")
            current = None
            continue
        if name in found:
            raise SliceError(f"line {number}: a second slice `{name}`")
        current = name
        found[name] = []
    if hidden:
        raise SliceError(f"the slice `{current}` ends hidden")
    return {name: dedent(lines) for name, lines in found.items()}


def dedent(lines: list[str]) -> list[str]:
    """`lines` without blank lines at either end, without the indentation all share, and
    with each blank line empty."""
    while lines and not lines[0].strip():
        lines = lines[1:]
    while lines and not lines[-1].strip():
        lines = lines[:-1]
    indents = [len(line) - len(line.lstrip(" ")) for line in lines if line.strip()]
    common = min(indents, default=0)
    return [line[common:].rstrip() if line.strip() else "" for line in lines]


def shown_files(root: Path) -> list[str]:
    """The Markdown and Swift files Git tracks or would track, as paths from `root`."""
    listed = subprocess.run(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard", "*.md", "*.swift"],
        cwd=root,
        check=True,
        capture_output=True,
        text=True,
    ).stdout.splitlines()
    return sorted(path for path in set(listed) if (root / path).is_file())


@dataclass
class Report:
    """What a run found: the problems, and each block's place against its slice for a fix."""

    problems: list[str]
    drifted: list[tuple[Block, list[str]]]
    checked: int = 0
    opted_out: int = 0


def check(root: Path, files: list[str]) -> Report:
    """Every shown block of `files` held to its marker, and every slice held to a block."""
    report = Report([], [])
    cache: dict[str, dict[str, list[str]] | SliceError] = {}
    shown: set[tuple[str, str]] = set()
    for path in files:
        text = (root / path).read_text(encoding="utf-8")
        for block in blocks(path, text):
            report_block(root, block, cache, shown, report)
        if path.endswith(".swift") and path.startswith(COMPILED):
            if "// snippet." in text:
                read_slices(root, path, cache)
    for path, found in sorted(cache.items()):
        if isinstance(found, SliceError):
            report.problems.append(f"{path}: {found}")
            continue
        for name in found:
            if (path, name) not in shown:
                report.problems.append(
                    f"{path}: the slice `{name}` is shown by no block; show it with "
                    f"`<!-- snippet: {path}#{name} -->` or remove its markers"
                )
    return report


def read_slices(
    root: Path, path: str, cache: dict[str, dict[str, list[str]] | SliceError]
) -> dict[str, list[str]] | SliceError:
    """The slices of `path`, read once."""
    if path not in cache:
        try:
            cache[path] = slices((root / path).read_text(encoding="utf-8"))
        except SliceError as error:
            cache[path] = error
    return cache[path]


def report_block(
    root: Path,
    block: Block,
    cache: dict[str, dict[str, list[str]] | SliceError],
    shown: set[tuple[str, str]],
    report: Report,
) -> None:
    """The problem with one block, if it has one."""
    where = f"{block.path}:{block.line}"
    marker = block.marker or ""
    if opt_out := NOT_COMPILED.match(marker):
        if not opt_out["reason"].strip():
            report.problems.append(f"{where}: `<!-- not compiled: -->` must say why")
        else:
            report.opted_out += 1
        return
    snippet = SNIPPET.match(marker)
    if snippet is None:
        report.problems.append(
            f"{where}: a `swift` block needs `<!-- snippet: <file>#<slice> -->` or "
            "`<!-- not compiled: <why> -->` as the last line before its fence "
            "(docs/guides/toolchains-and-ci.md, \"Sample code\")"
        )
        return
    path, name = snippet["path"], snippet["slice"]
    if not path.endswith(".swift") or not path.startswith(COMPILED) or ".." in path:
        report.problems.append(
            f"{where}: {path} is no Swift file of {', '.join(COMPILED)}, which the gate compiles"
        )
        return
    if not (root / path).is_file():
        report.problems.append(f"{where}: {path} does not exist")
        return
    found = read_slices(root, path, cache)
    if isinstance(found, SliceError):
        return
    if name not in found:
        report.problems.append(f"{where}: {path} has no slice `{name}` (`// snippet.{name}`)")
        return
    shown.add((path, name))
    report.checked += 1
    expected = found[name]
    if list(block.lines) != expected:
        diff = difflib.unified_diff(
            expected, list(block.lines), f"{path}#{name} (compiled)", f"{where} (shown)", lineterm=""
        )
        report.problems.append(
            f"{where}: differs from {path}#{name}; `scripts/check-snippets.py --fix` writes the "
            "compiled slice over the block\n" + "\n".join(diff)
        )
        report.drifted.append((block, expected))


def fix(root: Path, drifted: list[tuple[Block, list[str]]]) -> list[str]:
    """Write each slice over the block that shows it; the paths written."""
    by_path: dict[str, list[tuple[Block, list[str]]]] = {}
    for block, expected in drifted:
        by_path.setdefault(block.path, []).append((block, expected))
    for path, pairs in by_path.items():
        lines = (root / path).read_text(encoding="utf-8").split("\n")
        for block, expected in sorted(pairs, key=lambda pair: -pair[0].line):
            fence_line = lines[block.line - 1]
            if block.doc_prefix is not None:
                prefix = block.doc_prefix
                new = [f"{prefix} {line}" if line else prefix for line in expected]
            else:
                indent = " " * (len(fence_line) - len(fence_line.lstrip(" ")))
                new = [f"{indent}{line}" if line else "" for line in expected]
            lines[block.body.start : block.body.stop] = new
        (root / path).write_text("\n".join(lines), encoding="utf-8")
    return sorted(by_path)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    parser.add_argument("--fix", action="store_true", help="write each slice over its block")
    parser.add_argument("--summary", action="store_true", help="print the counts")
    arguments = parser.parse_args(argv)
    report = check(ROOT, shown_files(ROOT))
    if arguments.fix and report.drifted:
        for path in fix(ROOT, report.drifted):
            print(f"check-snippets: wrote {path}")
        report = check(ROOT, shown_files(ROOT))
    for problem in report.problems:
        print(f"check-snippets: {problem}", file=sys.stderr)
    if arguments.summary:
        print(f"check-snippets: {report.checked} blocks checked, {report.opted_out} not compiled")
    return 1 if report.problems else 0


if __name__ == "__main__":
    sys.exit(main())
