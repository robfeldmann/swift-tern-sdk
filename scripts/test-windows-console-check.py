#!/usr/bin/env python3
"""Test scripts/windows-console-check.py against a fake guest.

The fake is this file run as `test-windows-console-check.py --fake <case>` in the pty where
`ssh` would run: it prints what a Windows console's PowerShell script and `tty-example.exe`
print in that case, asks what a host asks, and checks what the script answers. The cases:
the plain path with DA1 forwarded (as `ESC [ c` and `ESC [ 0 c`) or not, with `ESC [ 6 n`
asked first and nothing printed until it is answered, with queries the script does not
know, with the output re-rendered among CSI, OSC and APC sequences, with modes or code
pages that differ after, with a program that exits 1, with no counter, with a program over
its time limit, with no closing marked line, with a command that ends 255, with standard
handles that are not consoles, with a recording that holds no `hello` the program sent
(empty, without one, or missing its marked line), and the pass-through path, where the
`hello` APC arrives and the script answers as Tern does through a ConPTY: the reply to the
`hello` at once and DA1 whenever it comes. `mise run test-scripts` runs it.
"""

from __future__ import annotations

import base64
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


HELLO_BODY = {"q": "hello", "v": [1], "app": "tty-example"}


def std(mode: int | None) -> str:
    return "none" if mode is None else f"0x{mode:08x}"


def marker(
    kind: str,
    input: int = 0x1F7,
    output: int = 0x7,
    tail: str = "",
    cpin: int = 437,
    cpout: int = 437,
    sin: int | None = 0x1F7,
    sout: int | None = 0x7,
) -> bytes:
    """A marked line as scripts/windows-console-check.ps1 prints it."""
    return (
        f"\r\nTERN-CONSOLE-{kind};in=0x{input:08x};out=0x{output:08x};cpin={cpin};cpout={cpout};"
        f"sin={std(sin)};sout={std(sout)};{tail}\r\n"
    ).encode()


def entry(direction: str, verb: str, body: dict[str, object]) -> str:
    """A line of the program's recording."""
    return json.dumps({"t": 1, "dir": direction, "verb": verb, "params": {}, "body": body}, separators=(",", ":"))


def record_line(*entries: str) -> bytes:
    """The recording's marked line, as the script prints it: the first 8 KiB, in base64."""
    data = "".join(line + "\n" for line in entries).encode()
    kept = base64.b64encode(data[:8192]).decode()
    return f"\r\nTERN-CONSOLE-RECORD;bytes={len(data)};b64={kept};\r\n".encode()


HELLO_RECORD = record_line(entry("out", "q", HELLO_BODY), entry("in", "r", {"r": "hello", "v": 1}))


def after(exit: str = "0", ms: int = 80, recording: bytes | None = None, **modes: int | None) -> bytes:
    """The closing marked line, and the recording's: the hello the program sent unless told."""
    return marker("AFTER", tail=f"exit={exit};ms={ms};", **modes) + (HELLO_RECORD if recording is None else recording)


def write(data: bytes) -> None:
    os.write(1, data)


def read_until(needle: bytes, timeout: float = TIMEOUT) -> bytes:
    """What the script wrote to the fake's input, up to and including `needle`, within
    `timeout` seconds."""
    received = b""
    deadline = time.monotonic() + timeout
    while needle not in received:
        if not select.select([0], [], [], max(0.0, deadline - time.monotonic()))[0]:
            sys.exit(f"the fake waited for {needle!r} and read {received!r}")
        received += os.read(0, 65536)
    return received[: received.index(needle) + len(needle)]


def pass_through(da1_with_hello: bool = True, da1_later: bool = True) -> None:
    """A host that passes the program's output through: the program's `hello` query, and
    DA1 with it or after Tern's reply to the `hello`, and Tern's replies decode as the
    program reads them. Tern replies to the `hello` at once, not when DA1 arrives."""
    write(marker("BEFORE"))
    write(ESC + b'_tsp;q;{"q":"hello","v":[1],"app":"tty-example"}' + ST)
    if da1_with_hello:
        write(ESC + b"[c")
        reply = read_until(DA1_ANSWER)
        body, answer = reply[len(ESC + b"]877;tsp;r;") :].split(ST)
        assert answer == DA1_ANSWER, reply
    else:
        # No DA1 query yet: the reply must not wait for one.
        reply = read_until(ST, timeout=0.8)
        body = reply[len(ESC + b"]877;tsp;r;") : -len(ST)]
    assert reply.startswith(ESC + b"]877;tsp;r;"), reply
    hello = json.loads(body)
    assert hello["r"] == "hello" and hello["v"] == 1 and hello["term"] == "tern", hello
    if not da1_with_hello and da1_later:
        write(ESC + b"[c")
        assert read_until(DA1_ANSWER, timeout=3.0) == DA1_ANSWER
    time.sleep(0.3)
    assert not select.select([0], [], [], 0)[0], "the script sent a key before the open message"
    write(ESC + b"[?2004h" + ESC + b"[>1u")
    write(ESC + b'_tsp;o;{"id":"s1","title":"Counter"}' + ST)
    write(ESC + b'_tsp;f;{"sf":"s1","s":1}' + ST)
    assert read_until(b"q") == b"q"
    write(ESC + b'_tsp;x;{"id":"s1"}' + ST + ESC + b"[<u" + ESC + b"[?2004l")
    write(after())


def rendered() -> None:
    """A host that re-renders: the same text among cursor, colour, OSC (BEL and ST ended) and
    APC sequences, between the words of the marked lines and between the counter's lines."""
    write(ESC + b"[?25l" + ESC + b"[2J" + ESC + b"[1;1H" + ESC + b"]0;ssh" + b"\x07")
    write(
        b"\r\nTERN-CONSOLE-" + ESC + b"[0m" + b"BEFORE;in=0x000001f7;out=" + ESC + b"[38;5;2m"
        + b"0x00000007;cpin=437;" + ESC + b"]0;title one" + b"\x07" + b"cpout=437;"
        + ESC + b"[K" + b"sin=0x000001f7;sout=" + ESC + b"_note" + ST + b"0x00000007;\r\n"
    )
    write(ESC + b"[c")
    read_until(DA1_ANSWER)
    write(
        ESC + b"[1;1H" + b"count:" + ESC + b"[1C" + b"0\r\n" + ESC + b"]2;title two" + ST
        + ESC + b"[1m[+1]" + ESC + b"[0m"
        + ESC + b"[1C" + ESC + b"[1m[Quit]" + ESC + b"[0m\r\n"
    )
    write(
        b"\r\nTERN-CONSOLE-AFTER;in=0x000001f7;out=0x000000" + ESC + b"[1C" + b"07;cpin=437;cpout=437;"
        + ESC + b"[42m" + b"sin=0x000001f7;sout=0x00000007;" + ESC + b"]0;x" + b"\x07"
        + b"exit=0;ms=" + ESC + b"[0m" + b"80;\r\n"
    )
    write(record_line(entry("out", "q", HELLO_BODY)))




def plain(
    forwarded: bool = True,
    first: bytes = b"",
    closing: bytes | None = None,
    before: bytes | None = None,
    da1: bytes = ESC + b"[c",
) -> None:
    """The plain path: what the host asks, DA1 forwarded when `forwarded`, then the counter."""
    if first:
        write(first)
        read_until(ESC + b"[1;1R")
    write(marker("BEFORE") if before is None else before)
    if forwarded:
        write(da1)
        read_until(DA1_ANSWER)
    write(COUNTER)
    write(after() if closing is None else closing)


FAKES = {
    "plain": lambda: plain(),
    "plain-not-forwarded": lambda: plain(forwarded=False),
    "cursor-position-first": lambda: plain(first=ESC + b"[6n"),
    "host-queries": lambda: plain(first=ESC + b"[6n" + ESC + b"[?9001h" + ESC + b"[?1004h"),
    "unknown-queries": lambda: (
        write(
            ESC + b"[>c" + ESC + b"[?2026$p" + ESC + b"[5n" + ESC + b"[>q" + ESC + b"[?u"
            + ESC + b"[18t" + ESC + b"[18t" + ESC + b"]10;?\x07" + ESC + b"P$qm" + ST
        ),
        plain(),
    ),
    "da1-with-zero": lambda: plain(da1=ESC + b"[0c"),
    "rendered": rendered,
    "input-mode-differs": lambda: plain(closing=after(input=0x207)),
    "output-mode-differs": lambda: plain(closing=after(output=0x3)),
    "input-code-page-differs": lambda: plain(closing=after(cpin=850)),
    "output-code-page-differs": lambda: plain(closing=after(cpout=65001)),
    "program-fails": lambda: plain(closing=after(exit="1")),
    "program-times-out": lambda: plain(closing=after(exit="timeout")),
    "slow": lambda: plain(closing=after(ms=9000)),
    "probe-ran-out": lambda: plain(forwarded=False, closing=after(ms=1050)),
    "no-counter": lambda: (write(marker("BEFORE")), write(after())),
    "no-after": lambda: (write(marker("BEFORE")), write(COUNTER)),
    "std-input-not-console-before": lambda: plain(before=marker("BEFORE", sin=None)),
    "std-output-not-console-after": lambda: plain(closing=after(sout=None)),
    "no-hello-in-recording": lambda: plain(
        closing=after(
            recording=record_line(
                entry("in", "r", {"r": "hello", "v": 1}),
                entry("in", "q", HELLO_BODY),
                entry("out", "r", HELLO_BODY),
                entry("out", "q", {"q": "other"}),
                entry("out", "f", {"s": 1, "ops": []}),
            )
        )
    ),
    "empty-recording": lambda: plain(closing=after(recording=record_line())),
    "no-record-line": lambda: plain(closing=after(recording=b"")),
    "never-opened": lambda: plain(
        before=marker("BEFORE", sin=None),
        closing=after(sin=None, sout=None, recording=record_line()),
    ),
    "markers-without-handles": lambda: plain(
        before=b"\r\nTERN-CONSOLE-BEFORE;in=0x000001f7;out=0x00000007;cpin=437;cpout=437;\r\n",
        closing=b"\r\nTERN-CONSOLE-AFTER;in=0x000001f7;out=0x00000007;cpin=437;cpout=437;exit=0;ms=80;\r\n",
    ),
    "long-recording": lambda: plain(
        closing=after(
            recording=record_line(
                entry("out", "q", HELLO_BODY),
                *[entry("in", "e", {"k": "x" * 60, "n": number}) for number in range(120)],
            )
        )
    ),
    "pass-through": pass_through,
    "pass-through-hello-before-da1": lambda: pass_through(da1_with_hello=False),
    "pass-through-no-da1": lambda: pass_through(da1_with_hello=False, da1_later=False),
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
        self.assertIn("path: plain; limit 5080 ms", summary)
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

    def test_the_hello_is_answered_at_once_and_da1_later(self) -> None:
        # The fake fails unless the OSC reply comes within 0.8 s of the hello with no DA1
        # query yet, and then unless a DA1 query that follows is answered.
        summary = self.passes("pass-through-hello-before-da1")
        self.assertIn("session: surface opened, q sent, close arrived", summary)
        self.assertIn("DA1: 1 query reached the terminal", summary)

    def test_a_pass_through_with_no_da1_still_completes(self) -> None:
        summary = self.passes("pass-through-no-da1")
        self.assertIn("DA1: no query reached the terminal", summary)
        self.assertIn("session: surface opened, q sent, close arrived", summary)

    def test_the_standard_handles_and_the_recording_are_reported(self) -> None:
        summary = self.passes("plain")
        self.assertIn(
            "modes before: input 0x000001f7 (ENABLE_PROCESSED_INPUT|ENABLE_LINE_INPUT|ENABLE_ECHO_INPUT"
            "|ENABLE_MOUSE_INPUT|ENABLE_INSERT_MODE|ENABLE_QUICK_EDIT_MODE",
            summary,
        )
        self.assertIn("standard handles 0x000001f7 in, 0x00000007 out", summary)
        self.assertIn("the hello the program sent is in it", summary)

    def test_a_recording_cut_at_8_kib_still_shows_its_hello(self) -> None:
        self.assertIn("the hello the program sent is in it", self.passes("long-recording"))

    def test_a_da1_written_as_esc_0_c_is_answered_and_counted(self) -> None:
        summary = self.passes("da1-with-zero")
        self.assertIn("DA1: 1 query reached the terminal", summary)
        self.assertIn("host queries: CSI c (DA1) x1", summary)

    def test_host_queries_that_are_not_known_are_listed_one_line_each(self) -> None:
        summary = self.passes("unknown-queries")
        for query, count in (
            (ESC + b"[>c", 1),
            (ESC + b"[?2026$p", 1),
            (ESC + b"[5n", 1),
            (ESC + b"[>q", 1),
            (ESC + b"[?u", 1),
            (ESC + b"[18t", 2),
            (ESC + b"]10;?\x07", 1),
            (ESC + b"P$qm" + ST, 1),
        ):
            self.assertIn(f"unknown host query, not answered: {query!r} x{count}", summary)
        self.assertEqual(summary.count("unknown host query"), 8, summary)

    def test_no_line_is_printed_when_every_host_query_is_known(self) -> None:
        for case in ("host-queries", "plain", "rendered"):
            self.assertNotIn("unknown host query", self.passes(case))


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
        self.fails("slow", "the program took 9000 ms, not under 5080 ms")

    def test_the_limit_can_be_set(self) -> None:
        result = check("plain", "--limit", "50")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("the program took 80 ms, not under 50 ms", result.stdout)

    def test_a_missing_counter_fails(self) -> None:
        self.fails("no-counter", "the counter's plain text (count: 0 / [+1] [Quit]) was not printed")

    def test_a_standard_input_handle_that_is_not_a_console_fails_with_its_own_reason(self) -> None:
        out = self.fails("std-input-not-console-before")
        self.assertIn("the standard input handle the program inherits is not a console's before", out)
        self.assertIn("standard handles not a console in, 0x00000007 out", out)
        self.assertNotIn("the standard output handle", out)

    def test_a_standard_output_handle_that_is_not_a_console_after_fails_with_its_own_reason(self) -> None:
        out = self.fails("std-output-not-console-after")
        self.assertIn("the standard output handle the program inherits is not a console's after", out)
        self.assertNotIn("the standard input handle", out)

    def test_a_recording_with_no_hello_the_program_sent_fails(self) -> None:
        out = self.fails("no-hello-in-recording")
        self.assertIn("holds no hello it sent", out)
        self.assertIn("the hello the program sent is not in it", out)

    def test_an_empty_recording_fails(self) -> None:
        out = self.fails("empty-recording")
        self.assertIn("holds no hello it sent", out)
        self.assertIn("recording: 0 bytes", out)

    def test_a_missing_recording_line_fails(self) -> None:
        self.fails("no-record-line", "the TERN-CONSOLE-RECORD line did not arrive")

    def test_a_program_that_never_opened_the_console_fails_for_both_reasons(self) -> None:
        self.fails(
            "never-opened",
            "the standard input handle the program inherits is not a console's before",
            "the standard output handle the program inherits is not a console's after",
            "holds no hello it sent",
        )

    def test_marked_lines_without_the_standard_handles_fail(self) -> None:
        self.fails(
            "markers-without-handles",
            "the TERN-CONSOLE-BEFORE line did not arrive",
            "the TERN-CONSOLE-AFTER line did not arrive",
            "the TERN-CONSOLE-RECORD line did not arrive",
        )

    def test_an_input_code_page_that_differs_fails(self) -> None:
        self.fails(
            "input-code-page-differs",
            "the console's code pages are 850 in, 437 out after, were 437 in, 437 out before",
        )

    def test_an_output_code_page_that_differs_fails(self) -> None:
        self.fails(
            "output-code-page-differs",
            "the console's code pages are 437 in, 65001 out after, were 437 in, 437 out before",
        )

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

    def test_help_shows_how_to_run_the_script_alone_and_that_the_program_is_built_first(self) -> None:
        result = subprocess.run([sys.executable, str(CHECK), "--help"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0)
        lines = [line.strip() for line in result.stdout.splitlines()]
        started = lines.index("mise run vm:windows-start")
        pushed = lines.index("mise run vm:windows-push")
        built = lines.index("mise run vm:windows-ssh -- swift build --product tty-example --package-path swift-tern-sdk")
        ran = next(index for index, line in enumerate(lines) if line.startswith("scripts/windows-console-check.py -- ssh -tt"))
        stopped = lines.index("mise run vm:windows-stop")
        self.assertLess(started, pushed)
        self.assertLess(pushed, built)
        self.assertLess(built, ran)
        self.assertLess(ran, stopped)
        self.assertIn("`tty-example` must be built there first", " ".join(lines))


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
