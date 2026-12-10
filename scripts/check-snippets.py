#!/usr/bin/env python3
"""Check that the Swift code the repository shows a reader is code that is compiled.

A shown block is a fenced code block whose info string's first word is `swift`, in any case,
in a Markdown file or in a Swift file's `///` documentation comment, at any indentation. The
last line before its opening fence that is not blank must be one of two HTML comments, which
render nowhere on GitHub, in DocC or in Xcode:

    <!-- snippet: Snippets/landing-page.swift#program -->
    <!-- not compiled: the API before 0.6.0, which no longer builds -->

The first names a slice of a Swift file under one of COMPILED, whose code the block must
show line for line; the second says why the block is compiled nowhere, and the reason may
not be empty. A slice is marked in its file as Swift's snippets mark one (SE-0356):
`// snippet.<id>` starts it, the next `// snippet.<id>` or `// snippet.end` or the end of
the file ends it, and `// snippet.hide` and `// snippet.show` leave the lines between them
out. The marker lines are never shown, the blank lines at either end are dropped, and the
indentation every remaining line has is removed. A slice that no block shows fails too, so
a marker cannot outlive its page. No file of `Tests/BuildFailures/` may hold a slice: no CI
job builds those pages.

A mirror is a copy of a slice in another compiled file, for a build that does not compile
the slice's own file (Xcode builds no snippet) or a file that needs the code beside its own:
`// mirror: <file>#<slice>` starts it and `// mirror.end` ends it, and it must hold the
slice's lines but its `import`s, which a function's body cannot hold. Mirrors are looked for
in every Swift file, and only a file of COMPILED, a build-failure control among them, may
hold one; a mirror marker may not stand inside a slice.

A block that is not closed (a closing fence carries an info string, or the file ends first)
fails and is never fixed. A `swift` fence the check cannot hold, in a blockquote or in a
`/** */` comment, fails with the form to write it in.

The check compares text alone: the builds and tests that compile the files of COMPILED
(`swift build`, `swift test`, `scripts/build-snippets.sh`) prove the slice builds. `--fix`
writes each slice over the block or mirror that shows it, which is how a change to compiled
code reaches the pages. `hk check` runs it as the step `snippets`.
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
# The folders whose Swift files a build of the gate compiles: the targets, the examples
# and the snippets.
COMPILED = ("Examples/", "Snippets/", "Sources/", "Tests/")
# The pages that must not build: none may hold a slice, and only a control may mirror one.
BUILD_FAILURES = "Tests/BuildFailures/"

FENCE = re.compile(r"^(?P<indent>\s*)(?P<fence>`{3,}|~{3,})(?P<info>[^`]*)$")
SNIPPET = re.compile(r"^<!-- snippet: (?P<path>[^#\s]+)#(?P<slice>[A-Za-z0-9_-]+) -->$")
NOT_COMPILED = re.compile(r"^<!-- not compiled:(?P<reason>.*)-->$")
MARKER = re.compile(r"^\s*// snippet\.(?P<id>[A-Za-z0-9_-]+)\s*$")
MIRROR = re.compile(r"^(?P<indent>\s*)// mirror: (?P<path>[^#\s]+)#(?P<slice>[A-Za-z0-9_-]+)\s*$")
MIRROR_END = re.compile(r"^\s*// mirror\.end\s*$")
IMPORT = re.compile(r"^(@\w+(\(.*\))?\s+)*(public\s+|internal\s+|package\s+)?import\s")
DOC_COMMENT = re.compile(r"^(?P<prefix>\s*///)(?P<rest>.*)$")
# A `swift` fence in a blockquote of a page, or in a `/** */` comment of a Swift file.
QUOTED_FENCE = re.compile(r"^\s*(>\s*)+(`{3,}|~{3,})\s*swift\b", re.IGNORECASE)
STARRED_FENCE = re.compile(r"^\s*(/\*\*?|\*)?\s*(`{3,}|~{3,})\s*swift\b", re.IGNORECASE)


class SliceError(Exception):
    """A slice that cannot be read: markers out of order."""


@dataclass(frozen=True)
class Block:
    """A shown `swift` block, or a mirror: where it is, what precedes it, the lines it
    shows and the indentation they are written at."""

    path: str
    # The 1-based line of the opening fence (of the mirror's marker), and the 0-based lines
    # of the body.
    line: int
    body: range
    lines: tuple[str, ...]
    marker: str | None
    closed: bool = True
    # The fence's indentation, after the `///` and its space in a documentation comment.
    indent: int = 0
    # The `///` and its indentation, for a block in a documentation comment.
    doc_prefix: str | None = None


def doc_comment_lines(text: str) -> list[tuple[str, str]]:
    """Each line of a Swift file: a documentation comment's without its `///` and the one
    space after it, with the prefix beside it; any other line with an empty prefix, which
    ends a comment's Markdown."""
    lines: list[tuple[str, str]] = []
    for line in text.split("\n"):
        match = DOC_COMMENT.match(line)
        if match is None:
            lines.append((line, ""))
            continue
        rest = match["rest"]
        lines.append((rest[1:] if rest.startswith(" ") else rest, match["prefix"]))
    return lines


def is_swift(info: str) -> bool:
    """Whether a fence's info string names Swift, as GitHub and DocC read it."""
    words = info.split()
    return bool(words) and words[0].rstrip(",").lower() == "swift"


def blocks(path: str, text: str) -> list[Block]:
    """The `swift` blocks of a file: Markdown's own, or a Swift file's comments'."""
    swift = path.endswith(".swift")
    lines = doc_comment_lines(text) if swift else [(line, "") for line in text.split("\n")]
    found: list[Block] = []
    index = 0
    while index < len(lines):
        line, prefix = lines[index]
        opening = FENCE.match(line) if prefix or not swift else None
        if opening is None:
            index += 1
            continue
        fence = opening["fence"]
        end = index + 1
        closed = False
        while end < len(lines):
            closing_line, closing_prefix = lines[end]
            if swift and closing_prefix != prefix:
                break
            closing = FENCE.match(closing_line)
            if closing and closing["fence"][0] == fence[0] and len(closing["fence"]) >= len(fence):
                closed = not closing["info"].strip()
                break
            end += 1
        if is_swift(opening["info"]):
            indent = len(opening["indent"])
            body = [strip_indent(text_line, indent) for text_line, _ in lines[index + 1 : end]]
            found.append(
                Block(
                    path,
                    index + 1,
                    range(index + 1, end),
                    tuple(body),
                    marker_before(lines, index, prefix if swift else None),
                    closed,
                    indent,
                    prefix if swift else None,
                )
            )
        if not closed:
            # What follows an unclosed fence is its body as Markdown reads it; a fence with
            # an info string where a close was meant opens the next block.
            index = end if end < len(lines) and FENCE.match(lines[end][0]) else end + 1
            continue
        index = end + 1
    return found


def hidden_fences(path: str, text: str) -> list[str]:
    """The `swift` fences of a file that the check cannot hold, each with where it is."""
    problems = []
    swift = path.endswith(".swift")
    for number, line in enumerate(text.split("\n"), start=1):
        if swift and not DOC_COMMENT.match(line) and STARRED_FENCE.match(line):
            problems.append(
                f"{path}:{number}: a `swift` fence outside a `///` comment is not checked; "
                "write the documentation comment with `///`"
            )
        elif not swift and QUOTED_FENCE.match(line):
            problems.append(
                f"{path}:{number}: a `swift` fence in a blockquote is not checked; "
                "show the code outside the quote"
            )
    return problems


def strip_indent(line: str, indent: int) -> str:
    """A body line without as much of the fence's indentation as it has."""
    removable = len(line) - len(line.lstrip(" "))
    return line[min(indent, removable) :]


def marker_before(lines: list[tuple[str, str]], index: int, prefix: str | None) -> str | None:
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
        if current is not None and (MIRROR.match(line) or MIRROR_END.match(line)):
            raise SliceError(f"line {number}: a mirror marker inside the slice `{current}`")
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


def mirrors(path: str, text: str) -> tuple[list[Block], list[str]]:
    """The mirrors of a Swift file, and the problems of their markers."""
    lines = text.split("\n")
    found: list[Block] = []
    problems: list[str] = []
    index = 0
    while index < len(lines):
        match = MIRROR.match(lines[index])
        if match is None:
            if MIRROR_END.match(lines[index]):
                problems.append(f"{path}:{index + 1}: `// mirror.end` outside a mirror")
            index += 1
            continue
        end = index + 1
        while end < len(lines) and not MIRROR_END.match(lines[end]) and not MIRROR.match(lines[end]):
            end += 1
        closed = end < len(lines) and MIRROR_END.match(lines[end]) is not None
        marker = f"<!-- snippet: {match['path']}#{match['slice']} -->"
        body = tuple(dedent(lines[index + 1 : end]))
        found.append(
            Block(path, index + 1, range(index + 1, end), body, marker, closed, len(match["indent"]))
        )
        index = end + 1 if closed else end
    return found, problems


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


def compiled_problem(path: str, mirror: bool = False) -> str | None:
    """Why `path` may not hold a slice (or, with `mirror`, a mirror), if it may not."""
    if not path.endswith(".swift") or not path.startswith(COMPILED) or ".." in path:
        return f"{path} is no Swift file of {', '.join(COMPILED)}, which the gate compiles"
    if not path.startswith(BUILD_FAILURES):
        return None
    if not mirror:
        return f"{path} is a build-failure page, which no CI job builds; a control may mirror a slice"
    if not Path(path).name.startswith("control-"):
        return f"{path} is a page that must not build; only a control (`control-*.swift`) may"
    return None


@dataclass
class Report:
    """What a run found: the problems, and each block's place against its slice for a fix."""

    problems: list[str]
    drifted: list[tuple[Block, list[str]]]
    checked: int = 0
    mirrored: int = 0
    opted_out: int = 0


class Checker:
    """One run over a list of files."""

    def __init__(self, root: Path) -> None:
        self.root = root
        self.report = Report([], [])
        self.cache: dict[str, dict[str, list[str]] | SliceError] = {}
        self.shown: set[tuple[str, str]] = set()

    def slices_of(self, path: str) -> dict[str, list[str]] | SliceError:
        """The slices of `path`, read once."""
        if path not in self.cache:
            try:
                self.cache[path] = slices((self.root / path).read_text(encoding="utf-8"))
            except SliceError as error:
                self.cache[path] = error
        return self.cache[path]

    def run(self, files: list[str]) -> Report:
        for path in files:
            text = (self.root / path).read_text(encoding="utf-8")
            self.report.problems.extend(hidden_fences(path, text))
            for block in blocks(path, text):
                self.block(block)
            if path.endswith(".swift"):
                found, problems = mirrors(path, text)
                self.report.problems.extend(problems)
                for mirror in found:
                    self.mirror(mirror)
                if "// snippet." in text:
                    self.slices_of(path)
        for path, found in sorted(self.cache.items()):
            if isinstance(found, SliceError):
                self.report.problems.append(f"{path}: {found}")
                continue
            if found and (reason := compiled_problem(path)):
                self.report.problems.append(f"{path}: holds a slice, but {reason}")
                continue
            for name in found:
                if (path, name) not in self.shown:
                    self.report.problems.append(
                        f"{path}: the slice `{name}` is shown by no block; show it with "
                        f"`<!-- snippet: {path}#{name} -->` or remove its markers"
                    )
        return self.report

    def slice_for(self, block: Block, where: str) -> list[str] | None:
        """The slice a block's marker names, or None with the problem reported."""
        snippet = SNIPPET.match(block.marker or "")
        assert snippet is not None
        path, name = snippet["path"], snippet["slice"]
        if reason := compiled_problem(path):
            self.report.problems.append(f"{where}: {reason}")
            return None
        if not (self.root / path).is_file():
            self.report.problems.append(f"{where}: {path} does not exist")
            return None
        found = self.slices_of(path)
        if isinstance(found, SliceError):
            return None
        if name not in found:
            self.report.problems.append(f"{where}: {path} has no slice `{name}` (`// snippet.{name}`)")
            return None
        return found[name]

    def compare(self, block: Block, where: str, expected: list[str], target: str) -> None:
        """A problem with a diff when `block` does not show `expected`."""
        if list(block.lines) == expected:
            return
        diff = difflib.unified_diff(
            expected, list(block.lines), f"{target} (compiled)", f"{where} (shown)", lineterm=""
        )
        self.report.problems.append(
            f"{where}: differs from {target}; `scripts/check-snippets.py --fix` writes the "
            "compiled slice over it\n" + "\n".join(diff)
        )
        self.report.drifted.append((block, expected))

    def block(self, block: Block) -> None:
        """The problem with one shown block, if it has one."""
        where = f"{block.path}:{block.line}"
        if not block.closed:
            self.report.problems.append(
                f"{where}: the `swift` block is not closed (a closing fence carries an info "
                "string, or the file ends first); it is not checked or fixed"
            )
            return
        marker = block.marker or ""
        if opt_out := NOT_COMPILED.match(marker):
            if not opt_out["reason"].strip():
                self.report.problems.append(f"{where}: `<!-- not compiled: -->` must say why")
            else:
                self.report.opted_out += 1
            return
        snippet = SNIPPET.match(marker)
        if snippet is None:
            self.report.problems.append(
                f"{where}: a `swift` block needs `<!-- snippet: <file>#<slice> -->` or "
                "`<!-- not compiled: <why> -->` as the last line before its fence "
                '(docs/guides/toolchains-and-ci.md, "Sample code")'
            )
            return
        expected = self.slice_for(block, where)
        if expected is None:
            return
        self.shown.add((snippet["path"], snippet["slice"]))
        self.report.checked += 1
        self.compare(block, where, expected, f"{snippet['path']}#{snippet['slice']}")

    def mirror(self, mirror: Block) -> None:
        """The problem with one mirror, if it has one."""
        where = f"{mirror.path}:{mirror.line}"
        if not mirror.closed:
            self.report.problems.append(f"{where}: the mirror has no `// mirror.end`")
            return
        if reason := compiled_problem(mirror.path, mirror=True):
            self.report.problems.append(f"{where}: holds a mirror, but {reason}")
            return
        expected = self.slice_for(mirror, where)
        if expected is None:
            return
        snippet = SNIPPET.match(mirror.marker or "")
        assert snippet is not None
        self.report.mirrored += 1
        without_imports = dedent([line for line in expected if not IMPORT.match(line)])
        self.compare(mirror, where, without_imports, f"{snippet['path']}#{snippet['slice']}")


def check(root: Path, files: list[str]) -> Report:
    """Every shown block and mirror of `files` held to its marker, and every slice to a
    block."""
    return Checker(root).run(files)


def fix(root: Path, drifted: list[tuple[Block, list[str]]]) -> list[str]:
    """Write each slice over the block or mirror that shows it; the paths written."""
    by_path: dict[str, list[tuple[Block, list[str]]]] = {}
    for block, expected in drifted:
        if block.closed:
            by_path.setdefault(block.path, []).append((block, expected))
    for path, pairs in by_path.items():
        lines = (root / path).read_text(encoding="utf-8").split("\n")
        for block, expected in sorted(pairs, key=lambda pair: -pair[0].line):
            indent = " " * block.indent
            if block.doc_prefix is not None:
                prefix = block.doc_prefix
                new = [f"{prefix} {indent}{line}" if line else prefix for line in expected]
            else:
                new = [f"{indent}{line}" if line else "" for line in expected]
            lines[block.body.start : block.body.stop] = new
        (root / path).write_text("\n".join(lines), encoding="utf-8")
    return sorted(by_path)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=(__doc__ or "").split("\n", 1)[0])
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
        print(
            f"check-snippets: {report.checked} blocks checked, {report.opted_out} not "
            f"compiled, {report.mirrored} mirrors checked"
        )
    return 1 if report.problems else 0


if __name__ == "__main__":
    sys.exit(main())
