#!/usr/bin/env python3
"""Compare the wire's sources and tests here with their originals in swift-tsp.

`TernWire` and its tests are copies of swift-tsp's `TSPWire` and `TSPWireTests`. For each
file under `Sources/TernWire/` and `Tests/TernWireTests/` this prints one line: `same`,
`names alone` (only the renames differ), `allowed` (it differs only in hunks
scripts/config/wire-origin.json lists) or `differs`, with a unified diff for each `differs`.
For each original with no copy it prints `not moved` and the reason the file lists, or
`missing` when the file lists none. Exits 0 when every file is accounted for, 1 when a file
differs beyond the list, an original is neither moved nor listed, or the list is stale, and
2 for a wrong call. Not part of the gate: it needs a swift-tsp repository.
"""

from __future__ import annotations

import argparse
import difflib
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
STATUS_WIDTH = max(len(s) for s in (SAME, NAMES_ALONE, ALLOWED, DIFFERS, NOT_MOVED, MISSING))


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
    holds as `copy` instead. Either side may be empty, for a pure insertion or removal."""

    reason: str
    original: tuple[str, ...]
    copy: tuple[str, ...]


@dataclass(frozen=True)
class Folder:
    original: str
    copy: str
    skip: tuple[str, ...]


@dataclass(frozen=True)
class Origin:
    commit: str
    renames: tuple[tuple[str, str], ...]
    folders: tuple[Folder, ...]
    hunks: dict[str, tuple[Hunk, ...]]
    not_moved: dict[str, str]
    added: dict[str, str]


def expect(condition: bool, message: str) -> None:
    if not condition:
        raise Usage(f"{SHOWN}: {message}")


def is_text_list(value: Any) -> bool:
    return isinstance(value, list) and all(isinstance(line, str) for line in value)


def parse_origin(data: Any) -> Origin:
    expect(isinstance(data, dict), "is not an object")
    unknown = set(data) - {"commit", "renames", "folders", "files", "added"}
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
            and is_text_list(entry.get("skip", [])),
            "a folder needs `original` and `copy` and may have a `skip` list",
        )
        folders.append(Folder(entry["original"], entry["copy"], tuple(entry.get("skip", []))))
    expect(bool(folders), "`folders` is empty")
    hunks: dict[str, tuple[Hunk, ...]] = {}
    not_moved: dict[str, str] = {}
    for path, entry in (data.get("files") or {}).items():
        expect(
            isinstance(entry, dict) and set(entry) in ({"hunks"}, {"notMoved"}),
            f"`{path}` needs `hunks` or `notMoved`, not both",
        )
        if "notMoved" in entry:
            expect(
                isinstance(entry["notMoved"], str) and entry["notMoved"].strip() != "",
                f"`{path}`'s `notMoved` needs a reason",
            )
            not_moved[path] = entry["notMoved"]
            continue
        listed = entry["hunks"]
        expect(isinstance(listed, list) and bool(listed), f"`{path}` lists no hunks")
        parsed = []
        for hunk in listed:
            expect(
                isinstance(hunk, dict)
                and set(hunk) == {"reason", "original", "copy"}
                and isinstance(hunk["reason"], str)
                and hunk["reason"].strip() != ""
                and is_text_list(hunk["original"])
                and is_text_list(hunk["copy"]),
                f"a hunk of `{path}` needs a `reason` and its `original` and `copy` lines",
            )
            parsed.append(Hunk(hunk["reason"], tuple(hunk["original"]), tuple(hunk["copy"])))
        hunks[path] = tuple(parsed)
    added = data.get("added") or {}
    expect(
        isinstance(added, dict) and all(isinstance(v, str) and v.strip() for v in added.values()),
        "`added` is not an object of paths to reasons",
    )
    return Origin(
        commit,
        tuple(renames.items()),
        tuple(folders),
        hunks,
        not_moved,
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

    def run(self, *arguments: str) -> subprocess.CompletedProcess[bytes]:
        try:
            return subprocess.run(
                ["git", "-c", "core.quotepath=off", "-C", str(self.path), *arguments],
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
        listing = self.git("ls-tree", "-r", "--name-only", "-z", self.commit, "--", folder + "/")
        return sorted(name for name in listing.split("\0") if name)

    def read(self, path: str) -> str:
        return self.git("show", f"{self.commit}:{path}")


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


def under(path: str, folder: str, skip: tuple[str, ...]) -> bool:
    relative = path[len(folder) + 1 :]
    return not any(relative == name or relative.startswith(name + "/") for name in skip)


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
        found = next(
            (h for h in unused if h.original == tuple(a[i1:i2]) and h.copy == tuple(b[j1:j2])),
            None,
        )
        if found is None:
            beyond = True
        else:
            unused.remove(found)
    problems = [f"lists a hunk that no longer applies: {h.reason}" for h in unused]
    diff = list(
        difflib.unified_diff(
            a, b, fromfile="original (renamed)", tofile="copy", lineterm="", n=2
        )
    )
    if beyond or problems:
        return DIFFERS, problems, diff
    return ALLOWED, [], []


def compare(origin: Origin, source: GitSource, root: Path) -> list[Result]:
    results: list[Result] = []
    original_names: set[str] = set()
    copy_names: set[str] = set()
    for folder in origin.folders:
        originals = {
            name: source.read(name)
            for name in source.files(folder.original)
            if under(name, folder.original, folder.skip)
        }
        copies = {}
        folder_root = root / folder.copy
        if folder_root.is_dir():
            for path in sorted(folder_root.rglob("*")):
                relative = path.relative_to(root).as_posix()
                if path.is_file() and under(relative, folder.copy, folder.skip):
                    copies[relative] = path
        for name, text in originals.items():
            copy_name = folder.copy + name[len(folder.original) :]
            reason = origin.not_moved.get(name)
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
            status, problems, diff = compare_text(
                text,
                copies[copy_name].read_text(encoding="utf-8"),
                origin.hunks.get(name, ()),
                origin.renames,
            )
            results.append(Result(status, copy_name, "; ".join(problems), diff))
        original_names.update(originals)
        original_copies = {
            folder.copy + name[len(folder.original) :] for name in originals
        }
        for copy_name in sorted(set(copies) - original_copies):
            reason = origin.added.get(copy_name)
            if reason is None:
                results.append(
                    Result(DIFFERS, copy_name, f"has no original and {SHOWN} does not list it")
                )
            else:
                results.append(Result(ALLOWED, copy_name, f"added: {reason}"))
        copy_names.update(copies)
    for name in sorted((set(origin.hunks) | set(origin.not_moved)) - original_names):
        results.append(Result(DIFFERS, name, f"is listed in {SHOWN} but is not an original"))
    for name in sorted(set(origin.added) - copy_names):
        results.append(Result(DIFFERS, name, f"is listed as added in {SHOWN} but is no file"))
    return results


def report(results: list[Result], origin: Origin, source: GitSource) -> tuple[list[str], int]:
    lines = []
    for result in results:
        line = f"{result.status:<{STATUS_WIDTH}}  {result.path}"
        lines.append(f"{line}: {result.note}" if result.note else line)
        if result.diff:
            lines.extend(f"    {row}" for row in result.diff)
    counts = {
        status: sum(r.status == status for r in results)
        for status in (SAME, NAMES_ALONE, ALLOWED, NOT_MOVED, DIFFERS, MISSING)
    }
    failing = counts[DIFFERS] + counts[MISSING]
    lines.append(
        f"wire:compare: {len(results)} files against swift-tsp {source.commit[:12]}: "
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
