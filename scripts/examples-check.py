#!/usr/bin/env python3
"""Run the built `ask`, `chat`, `dashboard`, `progress` and `table` examples on their plain path.

Each run sets `TERN_TSP=0`, so the program does not look for Tern, and the pinned environment
of `ExampleSupport` (`TERN_EXAMPLE_NOW`, `TERN_EXAMPLE_SEED`), in an environment of its own:
a scratch home and a working folder the script makes, with standard input from the script and
standard output and standard error piped back. The check asserts the exit status, that
standard output is exactly the text in `scripts/config/examples/` and that standard error is
empty, or for an error begins as the case says. The cases: `ask` given an answer, one in
spaces, a wrong one and none; `chat` given no line, lines, a line that quits, a line of
Escape alone, a line with an arrow key's escape in it and a last line with no newline;
`dashboard`'s stacked page; `progress` in real time; `table` over a folder, a folder with a
dangling link and a folder it cannot read (skipped as root, which can read it).
Takes the folder that holds the built programs (`swift build --show-bin-path`); `mise run
test-scripts` runs it after the builds.
"""

from __future__ import annotations

import difflib
import os
import subprocess
import sys
import tempfile
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

TIMEOUT = 60.0
EXPECTED = Path(__file__).resolve().parent / "config" / "examples"

# The pinned environment `Examples/ExampleSupport` reads, as `mise-tasks/record/examples` in
# swift-tsp pins the examples it records. The check sets nothing of the caller's.
PINS = {"TERN_EXAMPLE_NOW": "2026-08-29T12:00:00Z", "TERN_EXAMPLE_SEED": "1"}
# The time every file of a made folder has, so that no listing depends on when it was made.
MODIFIED = 1_788_004_800


def expected(name: str) -> str:
    """The text `scripts/config/examples/<name>.txt` holds, read as bytes so that no newline
    or space at its end is lost.

    Each file is the plain text of the TypeScript example, printed with bun 1.4.5 from
    `typescript/examples/<example>.tsx` of the Tern TypeScript SDK with swift-tsp's
    `scripts/examples/clock.ts` preloaded, under `TERN_TSP=0` in the same folder with the same
    standard input, and equal to the Swift program's byte for byte, except these, which hold
    what the Swift program prints by design:
    - `dashboard`: Swift's `plain` follows the Rust SDK's rules, which differ from
      TypeScript's `plain` in how it joins tabs, draws a badge and a dot in a text cell, and
      draws a meter (10 cells with `#` and `-`, TypeScript 8); `dashboard.tsx` also takes the
      width of a terminal, and the Swift example always 100.
    - every `chat` file: TypeScript prints "Escape quits." in its greeting, and Swift prints
      "/quit quits.", since a program reading lines cannot read the key.
    - `chat-escape`: a line of Escape alone quits, as `/quit` does; TypeScript answers such
      a line.
    - `chat-unterminated`: a last line with no newline is answered and `> ` is written again;
      TypeScript fails with `ERR_USE_AFTER_CLOSE` and exits 1.
    - `table-dangling`: a link to nothing is listed with its own size, and the program exits
      0; TypeScript's `statSync` fails with ENOENT and it exits 1.
    """
    return (EXPECTED / f"{name}.txt").read_bytes().decode("utf-8")


def work_folder(path: Path) -> None:
    """The folder the `table` runs list: the one `mise-tasks/record/examples` in swift-tsp
    makes, and a link."""
    for folder in ("docs", "src", ".git"):
        (path / folder).mkdir()
    for name, size in (("README.md", 312), ("notes.txt", 2150), ("archive.tar", 14_680_064)):
        with open(path / name, "wb") as file:
            file.truncate(size)
    (path / "current").symlink_to("notes.txt")


def dangling_folder(path: Path) -> None:
    """A file, a link to it, and a link to nothing."""
    (path / "README.md").write_bytes(b"hello")
    (path / "ok").symlink_to("README.md")
    (path / "broken").symlink_to("/nonexistent/target")


@dataclass(frozen=True)
class Case:
    """One run: the example, what it reads on standard input, the folder it runs in and what
    it must do: its exit status, the text file standard output equals and the text standard
    error begins with, which is empty when `error` is `None`. `mode` is the folder's, set
    once it is made. `unprivileged` marks a case that needs a user who is not root, since root
    can list a folder of any mode."""

    name: str
    example: str
    stdin: bytes = b""
    folder: Callable[[Path], None] | None = None
    output: str | None = None
    status: int = 0
    error: str | None = None
    mode: int = 0o755
    unprivileged: bool = False


CASES = [
    Case("ask, an answer", "ask", b"m\n", output="ask-medium"),
    Case("ask, an answer that is not a size", "ask", b"xl\n", output="ask-no-size"),
    Case("ask, an answer in spaces", "ask", b"  l \n", output="ask-large"),
    Case("ask, no answer", "ask", output="ask-no-answer"),
    Case("chat, no line", "chat", output="chat-no-line"),
    Case(
        "chat, lines",
        "chat",
        "hello\n\n  the quick  brown fox \n\U0001f600 a\n".encode(),
        output="chat-lines",
    ),
    Case("chat, a line that quits", "chat", b"hello\n/quit\nnever\n", output="chat-quit"),
    Case("chat, a line of Escape alone", "chat", b"hello\n\x1b\nnever\n", output="chat-escape"),
    Case("chat, an arrow key in a line", "chat", b"helo\x1b[Dl\n", output="chat-arrow"),
    Case("chat, a last line with no newline", "chat", b"hello", output="chat-unterminated"),
    Case("dashboard", "dashboard", output="dashboard"),
    Case("progress", "progress", output="progress"),
    Case("table", "table", folder=work_folder, output="table"),
    Case("table, a link to nothing", "table", folder=dangling_folder, output="table-dangling"),
    Case(
        "table, a folder it cannot list",
        "table",
        status=1,
        error="table: ",
        mode=0o111,
        unprivileged=True,
    ),
]


def run(binary: Path, case: Case) -> subprocess.CompletedProcess[bytes]:
    """The example in a fresh folder, with an environment of its own."""
    with tempfile.TemporaryDirectory() as root:
        home = Path(root) / "home"
        work = Path(root) / "work"
        home.mkdir()
        work.mkdir()
        if case.folder is not None:
            case.folder(work)
        for path in sorted(work.rglob("*")):
            os.utime(path, (MODIFIED, MODIFIED), follow_symlinks=False)
        os.utime(work, (MODIFIED, MODIFIED))
        work.chmod(case.mode)
        environment = {
            "HOME": str(home),
            "LANG": "en_US.UTF-8",
            "PATH": "/usr/bin:/bin",
            "TERM": "xterm-256color",
            "TERN_TSP": "0",
            "TZ": "UTC",
        } | PINS
        try:
            return subprocess.run(
                [str(binary / case.example)],
                input=case.stdin,
                capture_output=True,
                cwd=work,
                env=environment,
                timeout=TIMEOUT,
                check=False,
            )
        finally:
            work.chmod(0o755)


def check(binary: Path, case: Case) -> None:
    """The exit status, standard output and standard error of `case`."""
    done = run(binary, case)
    text = done.stdout.decode("utf-8")
    want = "" if case.output is None else expected(case.output)
    differences = "".join(
        difflib.unified_diff(
            want.splitlines(keepends=True),
            text.splitlines(keepends=True),
            "expected",
            "printed",
        )
    )
    assert text == want, f"{case.name}: standard output differs from the expected text:\n{differences}{text!r}"
    if case.error is None:
        assert done.stderr == b"", f"{case.name}: standard error is not empty: {done.stderr!r}"
    else:
        assert done.stderr.decode("utf-8", "replace").startswith(
            case.error
        ), f"{case.name}: standard error does not begin with {case.error!r}: {done.stderr!r}"
    assert done.returncode == case.status, f"{case.name}: the program exits {done.returncode}, not {case.status}"


def main() -> None:
    binary = Path(sys.argv[1]).resolve()
    for case in CASES:
        if case.unprivileged and os.geteuid() == 0:
            print(f"ok: {case.name}, skipped: root can list a folder of mode 111")
            continue
        check(binary, case)
        print(f"ok: {case.name}")


if __name__ == "__main__":
    main()
