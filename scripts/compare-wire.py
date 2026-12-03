#!/usr/bin/env python3
"""Compare the wire's sources and tests here with their originals in swift-tsp.

`TernWire` and its tests are copies of swift-tsp's `TSPWire` and `TSPWireTests`. For each
file under `Sources/TernWire/` and `Tests/TernWireTests/` this prints one line: `same`,
`names alone` (only the renames differ), `allowed` (it differs only in hunks
scripts/config/wire-origin.json lists, or the list calls it the package's own) or `differs`,
with a unified diff for each `differs`. Only `.swift` files are read as text; every other
file is compared as bytes. A symbolic link anywhere in a copy `differs`. For each original
with no copy it prints `not moved` and the reason the list gives, or `missing` when it gives
none. A folder the list skips prints one `skipped` line. Exits 0 when every file is accounted
for, 1 when a file differs beyond the list, an original is neither moved nor listed, or the
list is stale, and 2 for a wrong call. Not part of the gate: it needs a swift-tsp repository.
"""

from __future__ import annotations

import argparse
import difflib
import fnmatch
import json
import os
import re
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
CONFIG = ROOT / "scripts" / "config" / "wire-origin.json"
SHOWN = "scripts/config/wire-origin.json"

SAME = "same"
NAMES_ALONE = "names alone"
ALLOWED = "allowed"
DIFFERS = "differs"
NOT_MOVED = "not moved"
MISSING = "missing"
SKIPPED = "skipped"
STATUS_WIDTH = max(
    len(s) for s in (SAME, NAMES_ALONE, ALLOWED, DIFFERS, NOT_MOVED, MISSING, SKIPPED)
)

# A file a folder's own program leaves behind, not part of the package.
IGNORED_NAMES = frozenset({".DS_Store"})


# What a git hook sets to name its own repository, which `git -C` must not follow.
GIT_REPOSITORY_VARIABLES = (
    "GIT_ALTERNATE_OBJECT_DIRECTORIES",
    "GIT_COMMON_DIR",
    "GIT_DIR",
    "GIT_INDEX_FILE",
    "GIT_NAMESPACE",
    "GIT_OBJECT_DIRECTORY",
    "GIT_PREFIX",
    "GIT_WORK_TREE",
)


def git_environment() -> dict[str, str]:
    """The environment with no variable that names a repository."""
    return {k: v for k, v in os.environ.items() if k not in GIT_REPOSITORY_VARIABLES}


class Usage(Exception):
    """A wrong call: a source that is no repository, a revision it lacks, a malformed list."""


# The list ---------------------------------------------------------------------------------


@dataclass(frozen=True)
class Hunk:
    """A difference the list allows: the original's lines (after the renames) that the copy
    holds as `copy` instead. Either side may be empty, for a pure insertion or removal. A pure
    insertion names where it goes: `after` is the original's line before it, or `at_start`
    puts it at the start of the file."""

    reason: str
    original: tuple[str, ...]
    copy: tuple[str, ...]
    after: str | None = None
    at_start: bool = False


@dataclass(frozen=True)
class Folder:
    original: str
    copy: str
    skip: tuple[tuple[str, str], ...]  # a subfolder and the reason it is left out


@dataclass(frozen=True)
class Origin:
    commit: str
    renames: tuple[tuple[str, str], ...]
    folders: tuple[Folder, ...]
    hunks: dict[str, tuple[Hunk, ...]]
    not_moved: dict[str, str]
    not_moved_under: tuple[tuple[str, str], ...]  # a glob over originals and its reason
    own: dict[str, str]  # a file of the copy that stands where an original is, and why
    added: dict[str, str]


def expect(condition: bool, message: str) -> None:
    if not condition:
        raise Usage(f"{SHOWN}: {message}")


def is_text_list(value: Any) -> bool:
    return isinstance(value, list) and all(isinstance(line, str) for line in value)


def is_reason(value: Any) -> bool:
    return isinstance(value, str) and value.strip() != ""


def parse_origin(data: Any) -> Origin:
    expect(isinstance(data, dict), "is not an object")
    unknown = set(data) - {"commit", "renames", "folders", "files", "notMovedUnder", "added"}
    expect(not unknown, f"has unknown keys {sorted(unknown)}")
    commit = data.get("commit")
    expect(
        isinstance(commit, str) and re.fullmatch(r"[0-9a-f]{40}", commit) is not None,
        "`commit` is not a full commit hash",
    )
    renames = data.get("renames")
    expect(
        isinstance(renames, dict)
        and bool(renames)
        and all(isinstance(k, str) and k and isinstance(v, str) for k, v in renames.items()),
        "`renames` is not an object of names to their replacements",
    )
    folders = []
    for entry in data.get("folders") or []:
        expect(
            isinstance(entry, dict)
            and set(entry) <= {"original", "copy", "skip"}
            and isinstance(entry.get("original"), str)
            and isinstance(entry.get("copy"), str)
            and isinstance(entry.get("skip", {}), dict)
            and all(
                isinstance(name, str) and name and is_reason(why)
                for name, why in entry.get("skip", {}).items()
            ),
            "a folder needs `original` and `copy` and may have a `skip` object of "
            "subfolders to their reasons",
        )
        folders.append(
            Folder(entry["original"], entry["copy"], tuple(entry.get("skip", {}).items()))
        )
    expect(bool(folders), "`folders` is empty")
    hunks: dict[str, tuple[Hunk, ...]] = {}
    not_moved: dict[str, str] = {}
    own: dict[str, str] = {}
    for path, entry in (data.get("files") or {}).items():
        expect(
            isinstance(entry, dict) and len(entry) == 1 and set(entry) <= {"hunks", "notMoved", "own"},
            f"`{path}` needs one of `hunks`, `notMoved` or `own`",
        )
        for key, kind in (("notMoved", not_moved), ("own", own)):
            if key in entry:
                expect(is_reason(entry[key]), f"`{path}`'s `{key}` needs a reason")
                kind[path] = entry[key]
        if "hunks" not in entry:
            continue
        expect(
            path.endswith(".swift"),
            f"`{path}` lists hunks but is not a .swift file, so it is compared as bytes",
        )
        listed = entry["hunks"]
        expect(isinstance(listed, list) and bool(listed), f"`{path}` lists no hunks")
        parsed = []
        for hunk in listed:
            expect(
                isinstance(hunk, dict)
                and {"reason", "original", "copy"} <= set(hunk)
                and set(hunk) <= {"reason", "original", "copy", "after", "atStart"}
                and is_reason(hunk["reason"])
                and is_text_list(hunk["original"])
                and is_text_list(hunk["copy"]),
                f"a hunk of `{path}` needs a `reason` and its `original` and `copy` lines",
            )
            anchored = ("after" in hunk) + ("atStart" in hunk)
            expect(
                anchored == (0 if hunk["original"] else 1),
                f"a hunk of `{path}` with no original lines names where it goes with "
                "`after` (the original's line before it) or `atStart`, and no other hunk does",
            )
            expect(
                isinstance(hunk.get("after", ""), str) and hunk.get("atStart", True) is True,
                f"a hunk of `{path}` has an `after` that is not a line or an `atStart` that is not true",
            )
            parsed.append(
                Hunk(
                    hunk["reason"],
                    tuple(hunk["original"]),
                    tuple(hunk["copy"]),
                    hunk.get("after"),
                    hunk.get("atStart", False),
                )
            )
        hunks[path] = tuple(parsed)
    under_entries = data.get("notMovedUnder") or []
    expect(
        isinstance(under_entries, list)
        and all(
            isinstance(e, dict)
            and set(e) == {"pattern", "reason"}
            and isinstance(e["pattern"], str)
            and e["pattern"]
            and is_reason(e["reason"])
            for e in under_entries
        ),
        "`notMovedUnder` is not a list of a `pattern` and a `reason` each",
    )
    added = data.get("added") or {}
    expect(
        isinstance(added, dict) and all(is_reason(v) for v in added.values()),
        "`added` is not an object of paths to reasons",
    )
    return Origin(
        commit,
        tuple(renames.items()),
        tuple(folders),
        hunks,
        not_moved,
        tuple((e["pattern"], e["reason"]) for e in under_entries),
        own,
        dict(added),
    )


def load_origin(path: Path) -> Origin:
    try:
        return parse_origin(json.loads(path.read_text(encoding="utf-8")))
    except OSError as error:
        raise Usage(f"cannot read {path}: {error.strerror}") from error
    except json.JSONDecodeError as error:
        raise Usage(f"{path} is not JSON: {error}") from error


# The original -----------------------------------------------------------------------------


class GitSource:
    """The files of a swift-tsp commit, read with `git show` from a work tree or a git
    directory, never from a working tree's files."""

    def __init__(self, path: Path, rev: str) -> None:
        self.path = path
        if not path.is_dir():
            raise Usage(f"--source {path} is not a folder")
        done = self.run("rev-parse", "--verify", "--quiet", f"{rev}^{{commit}}")
        if done.returncode != 0:
            raise Usage(f"{rev} is not a commit of {path}, or {path} is no git repository")
        self.commit = done.stdout.decode("utf-8").strip()

    def run(
        self, *arguments: str, stdin: bytes | None = None
    ) -> subprocess.CompletedProcess[bytes]:
        try:
            return subprocess.run(
                ["git", "-C", str(self.path), *arguments],
                input=stdin,
                capture_output=True,
                check=False,
                env=git_environment(),
            )
        except FileNotFoundError as error:
            raise Usage("git is not installed") from error

    def git(self, *arguments: str) -> str:
        done = self.run(*arguments)
        if done.returncode != 0:
            raise Usage(
                f"git {' '.join(arguments)} failed in {self.path}: "
                f"{done.stderr.decode('utf-8', 'replace').strip()}"
            )
        return done.stdout.decode("utf-8")

    def files(self, folder: str) -> list[str]:
        listing = self.git(
            "ls-tree", "-r", "--full-tree", "--name-only", "-z", self.commit, "--", folder + "/"
        )
        return sorted(name for name in listing.split("\0") if name)

    def read_all(self, paths: list[str]) -> dict[str, bytes]:
        """The bytes of each file at the commit, from one `git cat-file --batch`, which
        applies no filter and no conversion."""
        if not paths:
            return {}
        wanted = "".join(f"{self.commit}:{path}\n" for path in paths).encode("utf-8")
        done = self.run("cat-file", "--batch", stdin=wanted)
        if done.returncode != 0:
            raise Usage(
                f"git cat-file failed in {self.path}: {done.stderr.decode('utf-8', 'replace').strip()}"
            )
        out, position, found = done.stdout, 0, {}
        for path in paths:
            end = out.index(b"\n", position)
            header = out[position:end].split(b" ")
            if len(header) != 3 or header[1] != b"blob":
                raise Usage(f"{path} is not a file at {self.commit[:12]} of {self.path}")
            size = int(header[2])
            found[path] = out[end + 1 : end + 1 + size]
            position = end + 1 + size + 1
        return found


# The comparison ---------------------------------------------------------------------------


@dataclass
class Result:
    status: str
    path: str
    note: str = ""
    diff: list[str] = field(default_factory=list)


def renamed(text: str, renames: tuple[tuple[str, str], ...]) -> str:
    for old, new in renames:
        text = text.replace(old, new)
    return text


def line_endings_unified(text: str) -> str:
    return text.replace("\r\n", "\n").replace("\r", "\n")


def hunk_fits(hunk: Hunk, a: list[str], i1: int, i2: int, b: list[str], j1: int, j2: int) -> bool:
    """Whether the difference of `a[i1:i2]` and `b[j1:j2]` is the hunk's, in its place. A pure
    insertion fits only where the hunk says, with the inserted lines slid up as far as they
    go, so that the line before it is not one the block itself ends with."""
    if hunk.original != tuple(a[i1:i2]):
        return False
    if hunk.original:
        return hunk.copy == tuple(b[j1:j2])
    block = list(b[j1:j2])
    while i1 > 0 and block and block[-1] == a[i1 - 1]:
        block.insert(0, a[i1 - 1])
        block.pop()
        i1 -= 1
    if hunk.copy != tuple(block):
        return False
    return i1 == 0 if hunk.at_start else (i1 > 0 and a[i1 - 1] == hunk.after)


def compare_text(
    original: str, copy: str, listed: tuple[Hunk, ...], renames: tuple[tuple[str, str], ...]
) -> tuple[str, list[str], list[str]]:
    """A file's status, the problems of its list (hunks that no longer apply), and the diff
    of the renamed original against the copy, empty when nothing differs."""
    expected = renamed(original, renames)
    if expected == copy:
        if listed:
            return DIFFERS, ["lists hunks but only the names differ"], []
        return (SAME if original == copy else NAMES_ALONE), [], []
    a, b = expected.split("\n"), copy.split("\n")
    unused = list(listed)
    beyond = False
    for tag, i1, i2, j1, j2 in difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes():
        if tag == "equal":
            continue
        found = next((h for h in unused if hunk_fits(h, a, i1, i2, b, j1, j2)), None)
        if found is None:
            beyond = True
        else:
            unused.remove(found)
    problems = [f"lists a hunk that no longer applies: {h.reason}" for h in unused]
    if line_endings_unified(expected) == line_endings_unified(copy):
        problems.append("differs from its original in its line endings only")
        beyond = True
    diff = list(
        difflib.unified_diff(
            a, b, fromfile="original (renamed)", tofile="copy", lineterm="", n=2
        )
    )
    if beyond or problems:
        return DIFFERS, problems, diff
    return ALLOWED, [], []


def compare_bytes(original: bytes, copy: bytes) -> tuple[str, str]:
    if original == copy:
        return SAME, ""
    return DIFFERS, f"differs from its original in its bytes ({len(original)} against {len(copy)})"


def decoded(data: bytes, path: str) -> str:
    try:
        return data.decode("utf-8")
    except UnicodeDecodeError as error:
        raise Usage(f"{path} is not UTF-8: {error}") from error


def read_copy(path: Path) -> bytes:
    try:
        return path.read_bytes()
    except OSError as error:
        raise Usage(f"cannot read {path}: {error.strerror}") from error


def walk_copy(folder_root: Path, root: Path) -> tuple[dict[str, Path], list[str]]:
    """The files under a copy's folder, and the symbolic links among its files and
    subfolders (which are not followed: SwiftPM would build what they point at)."""
    files: dict[str, Path] = {}
    links: list[str] = []
    for directory, subfolders, names in os.walk(folder_root):
        here = Path(directory)
        for name in sorted(subfolders):
            if (here / name).is_symlink():
                links.append((here / name).relative_to(root).as_posix())
        subfolders[:] = sorted(n for n in subfolders if not (here / n).is_symlink())
        for name in sorted(names):
            path = here / name
            if name in IGNORED_NAMES:
                continue
            if path.is_symlink():
                links.append(path.relative_to(root).as_posix())
            else:
                files[path.relative_to(root).as_posix()] = path
    return files, sorted(links)


def inside(path: str, folder: str, name: str) -> bool:
    return path.startswith(f"{folder}/{name}/")


def check_skips(folder: Folder, originals: list[str], copies: list[str]) -> None:
    """A skip may only leave out a folder with no Swift file on either side."""
    for name, _ in folder.skip:
        for side, paths, base in (
            ("original", originals, folder.original),
            ("copy", copies, folder.copy),
        ):
            if f"{base}/{name}" in paths:
                raise Usage(f"{SHOWN}: `skip` names {base}/{name}, which is a file, not a folder")
            swift = [p for p in paths if inside(p, base, name) and p.endswith(".swift")]
            if swift:
                raise Usage(
                    f"{SHOWN}: `skip` names {base}/{name}, which holds a Swift file "
                    f"({swift[0]}) on the {side} side, so it must be compared"
                )
        held = [p for p in originals if inside(p, folder.original, name)] + [
            p for p in copies if inside(p, folder.copy, name)
        ]
        if not held:
            raise Usage(f"{SHOWN}: `skip` names {folder.copy}/{name}, which holds no file")


def compare(origin: Origin, source: GitSource, root: Path) -> list[Result]:
    results: list[Result] = []
    original_names: set[str] = set()
    copy_names: set[str] = set()
    pattern_used = [False] * len(origin.not_moved_under)
    for folder in origin.folders:
        listed = source.files(folder.original)
        copies_all: dict[str, Path] = {}
        folder_root = root / folder.copy
        if folder_root.is_symlink():
            results.append(Result(DIFFERS, folder.copy, "is a symbolic link"))
        elif folder_root.is_dir():
            copies_all, links = walk_copy(folder_root, root)
            results.extend(Result(DIFFERS, link, "is a symbolic link") for link in links)
        check_skips(folder, listed, list(copies_all))
        for name, why in folder.skip:
            held_originals = sum(inside(p, folder.original, name) for p in listed)
            held_copies = sum(inside(p, folder.copy, name) for p in copies_all)
            results.append(
                Result(
                    SKIPPED,
                    f"{folder.copy}/{name}",
                    f"{held_originals} originals, {held_copies} copies: {why}",
                )
            )

        def kept(path: str, base: str) -> bool:
            return not any(inside(path, base, name) for name, _ in folder.skip)

        names = [n for n in listed if kept(n, folder.original)]
        copies = {n: p for n, p in copies_all.items() if kept(n, folder.copy)}
        bodies = source.read_all(
            [n for n in names if folder.copy + n[len(folder.original) :] in copies]
        )
        for name in names:
            copy_name = folder.copy + name[len(folder.original) :]
            reason = origin.not_moved.get(name)
            if reason is None:
                for index, (pattern, why) in enumerate(origin.not_moved_under):
                    if fnmatch.fnmatchcase(name, pattern):
                        reason, pattern_used[index] = why, True
                        break
            if copy_name not in copies:
                if reason is not None:
                    results.append(Result(NOT_MOVED, name, reason))
                else:
                    results.append(
                        Result(MISSING, name, f"has no copy and {SHOWN} does not list it")
                    )
                continue
            if reason is not None:
                results.append(
                    Result(DIFFERS, copy_name, f"{name} is listed as not moved but has a copy")
                )
                continue
            if name in origin.own:
                results.append(Result(ALLOWED, copy_name, f"own: {origin.own[name]}"))
                continue
            data = read_copy(copies[copy_name])
            if name.endswith(".swift"):
                status, problems, diff = compare_text(
                    decoded(bodies[name], name),
                    decoded(data, copy_name),
                    origin.hunks.get(name, ()),
                    origin.renames,
                )
                results.append(Result(status, copy_name, "; ".join(problems), diff))
            else:
                status, note = compare_bytes(bodies[name], data)
                results.append(Result(status, copy_name, note))
        original_names.update(names)
        original_copies = {folder.copy + n[len(folder.original) :] for n in names}
        for copy_name in sorted(set(copies) - original_copies):
            reason = origin.added.get(copy_name)
            if reason is None:
                results.append(
                    Result(DIFFERS, copy_name, f"has no original and {SHOWN} does not list it")
                )
            else:
                results.append(Result(ALLOWED, copy_name, f"added: {reason}"))
        copy_names.update(copies)
    for name in sorted((set(origin.hunks) | set(origin.not_moved) | set(origin.own)) - original_names):
        results.append(Result(DIFFERS, name, f"is listed in {SHOWN} but is not an original"))
    for name in sorted(set(origin.added) - copy_names):
        results.append(Result(DIFFERS, name, f"is listed as added in {SHOWN} but is no file"))
    for used, (pattern, why) in zip(pattern_used, origin.not_moved_under):
        if not used:
            results.append(
                Result(DIFFERS, pattern, f"is a `notMovedUnder` pattern in {SHOWN} that matches no original")
            )
    return results


def report(results: list[Result], origin: Origin, source: GitSource) -> tuple[list[str], int]:
    lines = []
    for result in results:
        line = f"{result.status:<{STATUS_WIDTH}}  {result.path}"
        lines.append(f"{line}: {result.note}" if result.note else line)
        if result.diff:
            lines.extend(f"    {row}" for row in result.diff)
    files = [r for r in results if r.status != SKIPPED]
    counts = {
        status: sum(r.status == status for r in files)
        for status in (SAME, NAMES_ALONE, ALLOWED, NOT_MOVED, DIFFERS, MISSING)
    }
    failing = counts[DIFFERS] + counts[MISSING]
    lines.append(
        f"wire:compare: {len(files)} files against swift-tsp {source.commit[:12]}: "
        f"{counts[SAME]} same, {counts[NAMES_ALONE]} names alone, {counts[ALLOWED]} allowed, "
        f"{counts[NOT_MOVED]} not moved, {counts[DIFFERS]} differs, {counts[MISSING]} missing"
    )
    if source.commit != origin.commit:
        lines.append(
            f"wire:compare: the wire came from {origin.commit[:12]}, not {source.commit[:12]}"
        )
    return lines, 1 if failing else 0


def main(argv: list[str] | None = None, root: Path = ROOT, config: Path = CONFIG) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument(
        "--source", required=True, type=Path, help="a swift-tsp work tree or git directory"
    )
    parser.add_argument(
        "--rev", metavar="COMMIT", help=f"the commit to read (default: the one {SHOWN} names)"
    )
    arguments = parser.parse_args(argv)
    try:
        origin = load_origin(config)
        source = GitSource(arguments.source, arguments.rev or origin.commit)
        lines, code = report(compare(origin, source, root), origin, source)
    except Usage as error:
        print(f"wire:compare: {error}", file=sys.stderr)
        return 2
    print("\n".join(lines))
    return code


if __name__ == "__main__":
    sys.exit(main())
