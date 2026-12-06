#!/usr/bin/env python3
"""Test scripts/windows-console-check.py against a fake guest.

The fake is this file run as `test-windows-console-check.py --fake <case>` in the pty where
`ssh` would run: it prints what a Windows console's PowerShell script and `tty-example.exe`
print in that case, asks what a host asks, and checks what the script answers. The cases:
the plain path with DA1 forwarded, with `ESC [ 6 n` asked first and nothing printed until it
is answered, with the output re-rendered among CSI sequences, with modes that differ after,
with a program that exits 1, with no counter, with a program over its time limit, with no
closing marked line and with a command that ends 255, and the pass-through path, where the
`hello` APC arrives and the script answers as Tern does through a ConPTY. `mise run
test-scripts` runs it.
"""

from __future__ import annotations

import importlib.util
import json
import os
import select
import subprocess
import sys
import time
import tty
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from scripted_terminal import DA1_ANSWER, ESC, ST, TIMEOUT, osc_message  # noqa: E402

CHECK = HERE / "windows-console-check.py"
COUNTER = b"count: 0\r\n[+1] [Quit]\r\n"


def marker(kind: str, input: int = 0x1F7, output: int = 0x7, tail: str = "") -> bytes:
    """A marked line as scripts/windows-console-check.ps1 prints it."""
    return f"\r\nTERN-CONSOLE-{kind};in=0x{input:08x};out=0x{output:08x};cpin=437;cpout=437;{tail}\r\n".encode()


def after(exit: str = "0", ms: int = 80, **modes: int) -> bytes:
    return marker("AFTER", tail=f"exit={exit};ms={ms};", **modes)


def write(data: bytes) -> None:
    os.write(1, data)


def read_until(needle: bytes) -> bytes:
    """What the script wrote to the fake's input, up to and including `needle`."""
    received = b""
    deadline = time.monotonic() + TIMEOUT
    while needle not in received:
        if not select.select([0], [], [], max(0.0, deadline - time.monotonic()))[0]:
            sys.exit(f"the fake waited for {needle!r} and read {received!r}")
        received += os.read(0, 65536)
    return received[: received.index(needle) + len(needle)]


def pass_through() -> None:
    """A host that passes the program's output through: the program's `hello` query and DA1
    arrive, and Tern's replies decode as the program reads them."""
    write(marker("BEFORE"))
    write(ESC + b'_tsp;q;{"q":"hello","v":[1],"app":"tty-example"}' + ST + ESC + b"[c")
    reply = read_until(DA1_ANSWER)
    assert reply.startswith(ESC + b"]877;tsp;r;"), reply
    body, answer = reply[len(ESC + b"]877;tsp;r;") :].split(ST)
    assert answer == DA1_ANSWER, reply
    hello = json.loads(body)
    assert hello["r"] == "hello" and hello["v"] == 1 and hello["term"] == "tern", hello
    time.sleep(0.3)
    assert not select.select([0], [], [], 0)[0], "the script sent a key before the open message"
    write(ESC + b"[?2004h" + ESC + b"[>1u")
    write(ESC + b'_tsp;o;{"id":"s1","title":"Counter"}' + ST)
    write(ESC + b'_tsp;f;{"sf":"s1","s":1}' + ST)
    assert read_until(b"q") == b"q"
    write(ESC + b'_tsp;x;{"id":"s1"}' + ST + ESC + b"[<u" + ESC + b"[?2004l")
    write(after())


def rendered() -> None:
    """A host that re-renders: the same text among cursor and colour sequences, and across
    the words of the marked lines."""
    write(ESC + b"[?25l" + ESC + b"[2J" + ESC + b"[1;1H" + ESC + b"]0;ssh" + b"\x07")
    write(
        b"\r\nTERN-CONSOLE-" + ESC + b"[0m" + b"BEFORE;in=0x000001f7;out=" + ESC + b"[38;5;2m"
        + b"0x00000007;cpin=437;" + ESC + b"[K" + b"cpout=437;\r\n"
    )
    write(ESC + b"[c")
    read_until(DA1_ANSWER)
    write(
        ESC + b"[1;1H" + b"count:" + ESC + b"[1C" + b"0\r\n" + ESC + b"[1m[+1]" + ESC + b"[0m"
        + ESC + b"[1C" + ESC + b"[1m[Quit]" + ESC + b"[0m\r\n"
    )
    write(
        b"\r\nTERN-CONSOLE-AFTER;in=0x000001f7;out=0x000000" + ESC + b"[1C" + b"07;cpin=437;cpout=437;"
        + ESC + b"[42m" + b"exit=0;ms=" + ESC + b"[0m" + b"80;\r\n"
    )


def plain(forwarded: bool = True, first: bytes = b"", closing: bytes | None = None) -> None:
    """The plain path: what the host asks, DA1 forwarded when `forwarded`, then the counter."""
    if first:
        write(first)
        read_until(ESC + b"[1;1R")
    write(marker("BEFORE"))
    if forwarded:
        write(ESC + b"[c")
        read_until(DA1_ANSWER)
    write(COUNTER)
    write(after() if closing is None else closing)


FAKES = {
    "plain": lambda: plain(),
    "plain-not-forwarded": lambda: plain(forwarded=False),
    "cursor-position-first": lambda: plain(first=ESC + b"[6n"),
    "host-queries": lambda: plain(first=ESC + b"[6n" + ESC + b"[?9001h" + ESC + b"[?1004h"),
    "rendered": rendered,
    "input-mode-differs": lambda: plain(closing=after(input=0x207)),
    "output-mode-differs": lambda: plain(closing=after(output=0x3)),
    "program-fails": lambda: plain(closing=after(exit="1")),
    "program-times-out": lambda: plain(closing=after(exit="timeout")),
    "slow": lambda: plain(closing=after(ms=9000)),
    "probe-ran-out": lambda: plain(forwarded=False, closing=after(ms=1050)),
    "no-counter": lambda: (write(marker("BEFORE")), write(after())),
    "no-after": lambda: (write(marker("BEFORE")), write(COUNTER)),
    "pass-through": pass_through,
}


def fake(case: str) -> None:
    tty.setraw(0)  # what ssh does to its terminal
    FAKES[case]()
    sys.exit(255 if case == "command-fails" else 0)


FAKES["command-fails"] = lambda: plain()


def check(case: str, *options: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(CHECK), *options, "--", sys.executable, str(Path(__file__).resolve()), "--fake", case],
        capture_output=True,
        text=True,
        timeout=60,
    )


class Passes(unittest.TestCase):
    def passes(self, case: str) -> str:
        result = check(case)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("windows-console-check: passed", result.stdout)
        return result.stdout

    def test_the_plain_path_with_da1_forwarded(self) -> None:
        summary = self.passes("plain")
        self.assertIn("hello: did not reach the terminal", summary)
        self.assertIn("DA1: 1 query reached the terminal", summary)
        self.assertIn("host queries: CSI c (DA1) x1", summary)
        self.assertIn("path: plain; limit 5030 ms", summary)
        self.assertIn("program: exit 0 in 80 ms", summary)

    def test_the_plain_path_where_the_host_asks_the_cursor_position_first(self) -> None:
        summary = self.passes("cursor-position-first")
        self.assertIn("host queries: CSI 6 n x1, CSI c (DA1) x1", summary)

    def test_the_hosts_other_start_queries_are_reported(self) -> None:
        summary = self.passes("host-queries")
        self.assertIn("CSI ? 1004 h x1", summary)
        self.assertIn("CSI ? 9001 h x1", summary)

    def test_a_host_that_forwards_no_da1_is_reported(self) -> None:
        summary = self.passes("plain-not-forwarded")
        self.assertIn("DA1: no query reached the terminal", summary)

    def test_output_re_rendered_among_cursor_and_colour_sequences(self) -> None:
        summary = self.passes("rendered")
        self.assertIn("program: exit 0 in 80 ms", summary)

    def test_a_probe_that_ran_out_is_reported_and_passes(self) -> None:
        self.assertIn("answered neither the hello nor DA1", self.passes("probe-ran-out"))

    def test_the_pass_through_path_decodes_what_the_script_sends(self) -> None:
        summary = self.passes("pass-through")
        self.assertIn("hello: reached the terminal as an APC string", summary)
        self.assertIn("path: pass-through; no time limit", summary)
        self.assertIn("session: surface opened, q sent, close arrived", summary)


class Fails(unittest.TestCase):
    def fails(self, case: str, *named: str) -> str:
        result = check(case)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("windows-console-check: FAILED", result.stdout)
        for text in named:
            self.assertIn(text, result.stdout)
        # The summary and the transcript come with a failure.
        self.assertIn("windows-console-check: what the host did", result.stdout)
        self.assertIn("transcript (bytes escaped):", result.stdout)
        self.assertIn("TERN-CONSOLE-BEFORE", result.stdout)
        return result.stdout

    def test_an_output_mode_that_differs_names_both_modes(self) -> None:
        self.fails(
            "output-mode-differs",
            "the console's output mode is 0x00000003 after, was 0x00000007 before",
            "lost ENABLE_VIRTUAL_TERMINAL_PROCESSING",
        )

    def test_an_input_mode_that_differs_names_both_modes(self) -> None:
        self.fails(
            "input-mode-differs",
            "the console's input mode is 0x00000207 after, was 0x000001f7 before",
            "gained ENABLE_VIRTUAL_TERMINAL_INPUT",
        )

    def test_a_program_that_exits_1_fails(self) -> None:
        self.fails("program-fails", "the program exited 1, not 0")

    def test_a_program_that_outran_the_script_fails(self) -> None:
        self.fails("program-times-out", "the program exited timeout, not 0")

    def test_a_program_over_the_limit_fails(self) -> None:
        self.fails("slow", "the program took 9000 ms, not under 5030 ms")

    def test_the_limit_can_be_set(self) -> None:
        result = check("plain", "--limit", "50")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("the program took 80 ms, not under 50 ms", result.stdout)

    def test_a_missing_counter_fails(self) -> None:
        self.fails("no-counter", "the counter's plain text (count: 0 / [+1] [Quit]) was not printed")

    def test_a_missing_closing_line_fails(self) -> None:
        self.fails("no-after", "the TERN-CONSOLE-AFTER line did not arrive")

    def test_a_command_that_ends_non_zero_fails(self) -> None:
        self.fails("command-fails", "the command ended with status 255, not 0")

    def test_a_command_past_its_deadline_is_ended(self) -> None:
        result = subprocess.run(
            [sys.executable, str(CHECK), "--timeout", "1", "--", "sleep", "30"],
            capture_output=True,
            text=True,
            timeout=60,
        )
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("did not end within its deadline", result.stdout)

    def test_no_command_is_refused(self) -> None:
        result = subprocess.run([sys.executable, str(CHECK)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 2)
        self.assertIn("after --", result.stderr)

    def test_help_shows_the_full_command(self) -> None:
        result = subprocess.run([sys.executable, str(CHECK), "--help"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0)
        self.assertIn("ssh -tt -F ~/.config/swift-tern-sdk/vm-ssh.config", result.stdout)
        self.assertIn("-File swift-tern-sdk/scripts/windows-console-check.ps1", result.stdout)


class Framing(unittest.TestCase):
    def test_an_osc_message_writes_c1_code_points_as_json_escapes(self) -> None:
        sent = osc_message(b"r", {"r": "hello", "app": "a\u0085b\u009cc\u00e9"})
        self.assertTrue(sent.startswith(ESC + b"]877;tsp;r;") and sent.endswith(ST), sent)
        self.assertNotIn(b"\xc2\x85", sent)
        self.assertNotIn(b"\xc2\x9c", sent)
        self.assertIn(b"\\u0085", sent)
        self.assertIn("é".encode(), sent)
        body = sent[len(ESC + b"]877;tsp;r;") : -len(ST)]
        self.assertEqual(json.loads(body)["app"], "a\u0085b\u009cc\u00e9")


if __name__ == "__main__":
    if sys.argv[1:2] == ["--fake"]:
        fake(sys.argv[2])
    else:
        unittest.main()
