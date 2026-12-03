#!/usr/bin/env python3
"""Run the oracles and compare what they write with the committed vectors.

An oracle is a small program that calls Stencil's own SDK on fixed inputs and writes what
the SDK returns, one vector file in Tests/Vectors/. The SDK is the checkout
scripts/config/tern-sdk.json pins, fetched into .tools/tern-sdk/<commit>/ the first time
and never changed afterwards. Without arguments, every oracle writes into a temporary
folder and each file is compared with the committed one; with --write, the committed
files are replaced.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PIN = ROOT / "scripts" / "config" / "tern-sdk.json"
VECTORS = ROOT / "Tests" / "Vectors"
EXCERPT = 160


@dataclass(frozen=True)
class Oracle:
    """A program, and the vector file (in Tests/Vectors/) it writes to stdout."""

    vector: str
    command: list[str]


def oracles(sdk: Path) -> list[Oracle]:
    return [
        Oracle(
            "reconciler-pairs.jsonl",
            ["bun", "Oracles/typescript/reconciler-pairs.ts", str(sdk / "typescript")],
        ),
    ]


class Failure(Exception):
    """A problem with the harness or its inputs, not a vector that differs."""


def git(folder: Path, *args: str) -> str:
    env = {**os.environ, "GIT_TERMINAL_PROMPT": "0"}
    done = subprocess.run(
        ["git", "-C", str(folder), *args],
        capture_output=True,
        text=True,
        env=env,
    )
    if done.returncode != 0:
        raise Failure(f"git {' '.join(args)} failed: {done.stderr.strip()}")
    return done.stdout.strip()


def read_pin() -> tuple[str, str]:
    try:
        pin = json.loads(PIN.read_text())
        repository, commit = pin["repository"], pin["commit"]
    except (OSError, ValueError, KeyError) as error:
        raise Failure(f"{PIN.relative_to(ROOT)} must name a repository and a commit: {error}")
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise Failure(f"{PIN.relative_to(ROOT)}: `{commit}` is not a full commit hash")
    return repository, commit


def verify(checkout: Path, commit: str) -> None:
    """The checkout is the pinned commit, with no change to its tracked files."""
    shown = checkout.relative_to(ROOT)
    head = git(checkout, "rev-parse", "HEAD")
    if head != commit:
        raise Failure(f"{shown} is at {head}, not the pinned {commit}; remove it")
    if git(checkout, "status", "--porcelain"):
        raise Failure(f"{shown} has changes; remove it")


def fetch(repository: str, commit: str, checkout: Path) -> None:
    """Fetch exactly `commit` into a folder of its own, and rename it into place once
    its HEAD is the commit, so a failed fetch leaves no checkout behind."""
    print(f"oracles: fetching {commit} of {repository}", file=sys.stderr)
    checkout.parent.mkdir(parents=True, exist_ok=True)
    partial = Path(tempfile.mkdtemp(prefix=f"{commit}.partial.", dir=checkout.parent))
    try:
        git(partial, "init", "--quiet")
        git(partial, "remote", "add", "origin", repository)
        try:
            git(partial, "fetch", "--quiet", "--depth", "1", "origin", commit)
        except Failure as error:
            raise Failure(f"cannot fetch commit {commit} of {repository}: {error}")
        git(partial, "-c", "advice.detachedHead=false", "checkout", "--quiet", "FETCH_HEAD")
        verify(partial, commit)
        partial.rename(checkout)
    except BaseException:
        shutil.rmtree(partial, ignore_errors=True)
        raise


def pinned_bun() -> str:
    with (ROOT / "mise.toml").open("rb") as file:
        return str(tomllib.load(file)["tools"]["bun"])


def check_bun() -> None:
    """The vectors move with Bun, so a run uses the version mise.toml pins."""
    want = pinned_bun()
    try:
        got = subprocess.run(
            ["bun", "--version"], capture_output=True, text=True, check=True
        ).stdout.strip()
    except (OSError, subprocess.CalledProcessError) as error:
        raise Failure(f"bun {want} is needed: run this through `mise run oracles` ({error})")
    if got != want:
        raise Failure(f"bun is {got}, not the {want} mise.toml pins: use `mise run oracles`")


def run(oracle: Oracle, into: Path) -> Path:
    out = into / oracle.vector
    with out.open("wb") as file:
        done = subprocess.run(oracle.command, cwd=ROOT, stdout=file)
    if done.returncode != 0:
        raise Failure(f"{' '.join(oracle.command)} exited {done.returncode}")
    return out


def install(written: Path, committed: Path) -> None:
    """Replace the committed file with the oracle's output, never half written."""
    partial = committed.with_name(f".{committed.name}.partial")
    shutil.copyfile(written, partial)
    os.replace(partial, committed)


def excerpt(line: str | None, column: int) -> str:
    """The part of a line around the column where it first differs."""
    if line is None:
        return "(no such line)"
    start = max(0, column - EXCERPT // 4)
    shown = line[start : start + EXCERPT]
    return ("…" if start else "") + shown + ("…" if start + EXCERPT < len(line) else "")


def first_difference(committed: bytes, written: bytes) -> str:
    """Where two files first differ: the line and column, and the two lines."""
    have = committed.decode("utf-8", errors="replace").split("\n")
    want = written.decode("utf-8", errors="replace").split("\n")
    for number in range(max(len(have), len(want))):
        a = have[number] if number < len(have) else None
        b = want[number] if number < len(want) else None
        if a != b:
            column = next(
                (i for i, (x, y) in enumerate(zip(a or "", b or "")) if x != y),
                min(len(a or ""), len(b or "")),
            )
            return (
                f"first at line {number + 1}, column {column + 1}\n"
                f"  committed: {excerpt(a, column)}\n"
                f"  oracle:    {excerpt(b, column)}"
            )
    raise AssertionError("the files are equal")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument(
        "--write", action="store_true", help="replace the committed vectors with the oracles' output"
    )
    arguments = parser.parse_args()
    try:
        repository, commit = read_pin()
        checkout = ROOT / ".tools" / "tern-sdk" / commit
        if checkout.exists():
            verify(checkout, commit)
        else:
            fetch(repository, commit, checkout)
        check_bun()
        programs = oracles(checkout)
        VECTORS.mkdir(parents=True, exist_ok=True)
        stale = [] if arguments.write else sorted(
            path.name
            for path in VECTORS.iterdir()
            if path.name not in {program.vector for program in programs}
        )
        failed = False
        with tempfile.TemporaryDirectory(prefix="oracles.") as temporary:
            for program in programs:
                written = run(program, Path(temporary))
                committed = VECTORS / program.vector
                shown = committed.relative_to(ROOT)
                if arguments.write:
                    install(written, committed)
                    lines = committed.read_bytes().count(b"\n")
                    print(f"oracles: wrote {shown} ({lines} lines)")
                elif not committed.exists():
                    print(f"oracles: {shown} is missing", file=sys.stderr)
                    failed = True
                elif committed.read_bytes() != written.read_bytes():
                    difference = first_difference(committed.read_bytes(), written.read_bytes())
                    print(
                        f"oracles: {shown} differs from what its oracle wrote, {difference}",
                        file=sys.stderr,
                    )
                    failed = True
                else:
                    print(f"oracles: {shown} matches")
        for name in stale:
            print(
                f"oracles: Tests/Vectors/{name} has no oracle; a vector is never written by hand",
                file=sys.stderr,
            )
            failed = True
        return 1 if failed else 0
    except Failure as error:
        print(f"oracles: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
