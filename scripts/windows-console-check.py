#!/usr/bin/env python3
"""Run `tty-example.exe` in the Windows guest's real console and judge what it did.

Takes the command that reaches the guest after `--` and runs it on a pseudo-terminal of its
own, as a terminal would. The command is `scripts/windows-console-check.ps1` over
`ssh -tt`, which Windows' OpenSSH server answers with a ConPTY hosted by Windows' own
conhost. The script reads what the guest prints and answers the host's queries (`ESC [ 6 n`
with `ESC [ 1 ; 1 R`, DA1 with the answer `scripted_terminal.py` uses).

It passes when both marked lines of the PowerShell script arrived, the process's standard
input and output handles, the ones the program inherits, were consoles' before and after, the
console's input and output modes and its code pages are the same after the program as before,
the program exited 0, the command itself ended 0, the program's own recording (the third
marked line) holds the `hello` it sent, which shows the program opened the terminal and its
console code ran, and the program printed the counter as plain text in less than the limit:
the probe's wait (the hello reply's timeout of `ProgramSession`, the delay of an undecided
escape sequence and the drain after a handshake with no answer) plus an allowance for
starting a program in a virtual machine. That is the path conhost's re-rendering leaves,
which drops the APC string of the `hello` query, so `Session.connect` returns nil after the
probe.

If the `hello` APC string does reach this side, as through a host that passes output
through, the script says so and goes on as Tern does through a ConPTY: the `hello` reply as
OSC 877 the moment the query is seen, the DA1 answer whenever the program's DA1 arrives, the
surface's open message, `q`, the close and the exit. That branch is reported as such, and has
no time limit.

Host queries that are none of the four above (DA2, DECRQM, other DSR, the kitty keyboard
flags, a colour query and so on) are not answered; each is listed in the summary, so a new
one is seen.

The summary of what the host did is always printed. A failure prints which condition
failed and then the transcript, bytes escaped. `mise run test-scripts` runs the tests of
this script against a fake guest.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import select
import signal
import sys
import time
from dataclasses import dataclass, field

from scripted_terminal import DA1_ANSWER, ESC, Pty, hello_body, osc_message

# What `ProgramSession` waits at most for the `hello` reply, then for an escape sequence
# that may go on (Sources/TernCore/ProgramSession.swift: `helloTimeout` and
# `undecidedInputDelay`), what `TerminalDriver.abandon()` then reads for after a handshake
# that got no answer (Sources/TernSDK/Terminal/TerminalDriver.swift: 50 ms), and what the
# program gets for starting, attaching to the console and exiting in a virtual machine,
# which nothing measured.
HELLO_TIMEOUT_MS = 1_000
UNDECIDED_INPUT_MS = 30
DRAIN_MS = 50
START_ALLOWANCE_MS = 4_000
LIMIT_MS = HELLO_TIMEOUT_MS + UNDECIDED_INPUT_MS + DRAIN_MS + START_ALLOWANCE_MS
DEADLINE = 180.0  # the whole command: ssh, PowerShell's compile of its probe, the program
SIZE = (30, 120)
DUMP_LIMIT = 262_144
COUNTER = ("count: 0", "[+1] [Quit]")

GUEST_COMMAND = (
    "scripts/windows-console-check.py -- ssh -tt -F ~/.config/swift-tern-sdk/vm-ssh.config "
    "swift-tern-sdk-windows-11 powershell -NoProfile -ExecutionPolicy Bypass "
    "-File swift-tern-sdk/scripts/windows-console-check.ps1"
)

# Every host query, and the `hello` query of the program: DA1 is `ESC [ c` or `ESC [ 0 c`.
QUERY = re.compile(
    rb"\x1b\[(?P<csi>6n|0?c|\?9001h|\?1004h)|\x1b_tsp;q;(?P<hello>.*?)\x1b\\", re.DOTALL
)
OPEN = re.compile(rb"\x1b_tsp;o;(?P<body>.*?)\x1b\\", re.DOTALL)
CLOSE = re.compile(rb"\x1b_tsp;x;(?P<body>.*?)\x1b\\", re.DOTALL)
STRINGS = re.compile(rb"\x1b[\]_P^X][^\x07\x1b]*(?:\x07|\x1b\\)")
CSI = re.compile(rb"\x1b\[[0-?]*[ -/]*[@-~]")
# What else a host may ask: DA2 and DA3, DECRQM, DSR other than the cursor position, the
# terminal's version, the kitty keyboard flags, the window's size, a colour query (OSC with
# `?`) and DECRQSS. None is answered; each is reported.
UNKNOWN = re.compile(
    rb"\x1b\[(?:[>=][0-9;]*c|[0-9;?]*\$p|\??[0-9;]*n|>[0-9;]*q|\?[0-9;]*u|[0-9;]*t)"
    rb"|\x1b\][0-9;]*;\?(?:\x07|\x1b\\)"
    rb"|\x1bP\$q[^\x07\x1b]*(?:\x07|\x1b\\)"
)
HANDLE = r"(?:0x[0-9a-f]{8}|none)"
STATE = (
    r"in=0x(?P<input>[0-9a-f]{8});out=0x(?P<output>[0-9a-f]{8});"
    r"cpin=(?P<cpin>\d+);cpout=(?P<cpout>\d+);"
    rf"sin=(?P<sin>{HANDLE});sout=(?P<sout>{HANDLE});"
)
BEFORE = re.compile("TERN-CONSOLE-BEFORE;" + STATE)
AFTER = re.compile("TERN-CONSOLE-AFTER;" + STATE + r"exit=(?P<exit>-?\d+|timeout);ms=(?P<ms>\d+);")
RECORD = re.compile(r"TERN-CONSOLE-RECORD;bytes=(?P<bytes>\d+);b64=(?P<b64>[A-Za-z0-9+/=]*);")

INPUT_FLAGS = {
    0x1: "ENABLE_PROCESSED_INPUT",
    0x2: "ENABLE_LINE_INPUT",
    0x4: "ENABLE_ECHO_INPUT",
    0x8: "ENABLE_WINDOW_INPUT",
    0x10: "ENABLE_MOUSE_INPUT",
    0x20: "ENABLE_INSERT_MODE",
    0x40: "ENABLE_QUICK_EDIT_MODE",
    0x80: "ENABLE_EXTENDED_FLAGS",
    0x100: "ENABLE_AUTO_POSITION",
    0x200: "ENABLE_VIRTUAL_TERMINAL_INPUT",
}
OUTPUT_FLAGS = {
    0x1: "ENABLE_PROCESSED_OUTPUT",
    0x2: "ENABLE_WRAP_AT_EOL_OUTPUT",
    0x4: "ENABLE_VIRTUAL_TERMINAL_PROCESSING",
    0x8: "DISABLE_NEWLINE_AUTO_RETURN",
    0x10: "ENABLE_LVB_GRID_WORLDWIDE",
}
QUERY_NAMES = {
    b"6n": "CSI 6 n",
    b"c": "CSI c (DA1)",
    b"?9001h": "CSI ? 9001 h",
    b"?1004h": "CSI ? 1004 h",
}


@dataclass
class Console:
    """What one marked line holds: the console's modes and code pages, and the modes of the
    process's standard handles (None for one that is not a console's)."""

    input: int
    output: int
    input_page: int
    output_page: int
    std_input: int | None
    std_output: int | None


def flags(mode: int, names: dict[int, str]) -> str:
    """The names of the bits set in `mode`, the unnamed ones as hex."""
    known = [name for bit, name in names.items() if mode & bit]
    unknown = mode & ~sum(names)
    return "|".join(known + ([f"0x{unknown:x}"] if unknown else [])) or "none"


def describe(console: Console) -> str:
    def handle(mode: int | None) -> str:
        return "not a console" if mode is None else f"0x{mode:08x}"

    return (
        f"input 0x{console.input:08x} ({flags(console.input, INPUT_FLAGS)}), "
        f"output 0x{console.output:08x} ({flags(console.output, OUTPUT_FLAGS)}), "
        f"code pages {console.input_page} in, {console.output_page} out, "
        f"standard handles {handle(console.std_input)} in, {handle(console.std_output)} out"
    )


def change(name: str, before: int, after: int, names: dict[int, str]) -> str:
    """How a mode differs, in the bits it gained and lost."""
    gained, lost = flags(after & ~before, names), flags(before & ~after, names)
    return (
        f"the console's {name} mode is 0x{after:08x} after, was 0x{before:08x} before "
        f"(gained {gained}, lost {lost})"
    )


@dataclass
class Host:
    """What the host in front of the program did, as far as this side of the pty sees, and
    the answers it was given."""

    write: object  # takes the bytes to write to the host's input
    transcript: bytes = b""
    handled: set[int] = field(default_factory=set)
    queries: dict[str, int] = field(default_factory=dict)
    da1: int = 0
    hello: bytes | None = None
    replied_at: int | None = None
    opened: bool = False
    quit_sent: bool = False
    closed: bool = False

    def step(self) -> None:
        """Answers what arrived since the last call."""
        for match in QUERY.finditer(self.transcript):
            if match.start() in self.handled:
                continue
            self.handled.add(match.start())
            if match.group("hello") is not None:
                if self.hello is None and b'"q":"hello"' in match.group("hello"):
                    # Tern replies at once, whatever else the host has still to answer.
                    self.hello = match.group("hello")
                    self.write(osc_message(b"r", hello_body()))
                    self.replied_at = match.end()
                continue
            kind = match.group("csi")
            kind = b"c" if kind == b"0c" else kind
            self.queries[QUERY_NAMES[kind]] = self.queries.get(QUERY_NAMES[kind], 0) + 1
            if kind == b"6n":
                self.write(ESC + b"[1;1R")
            elif kind == b"c":
                self.da1 += 1
                self.write(DA1_ANSWER)
        if self.replied_at is not None:
            rest = self.transcript[self.replied_at :]
            if OPEN.search(rest):
                self.opened = True
                if not self.quit_sent:
                    self.write(b"q")
                    self.quit_sent = True
            self.closed = CLOSE.search(rest) is not None


@dataclass
class Result:
    host: Host
    status: int | None
    timed_out: bool


def run(command: list[str], deadline: float) -> Result:
    """Runs `command` on a pty of its own, answering the host, until it ends."""
    terminal = Pty(command[0], arguments=tuple(command[1:]), size=SIZE)
    host = Host(write=lambda data: os.write(terminal.master, data))

    def pump(wait: float) -> bool:
        if not select.select([terminal.master], [], [], wait)[0]:
            return True
        try:
            data = os.read(terminal.master, 65536)
        except OSError:
            return False
        host.transcript += data
        return bool(data)

    def stop(signum: int, frame: object) -> None:
        raise SystemExit(128 + signum)

    signal.signal(signal.SIGTERM, stop)
    limit = time.monotonic() + deadline
    timed_out = False
    try:
        while terminal.proc.poll() is None:
            pump(0.05)
            host.step()
            if time.monotonic() > limit:
                timed_out = True
                break
        else:
            # What was written before the exit, up to a quiet moment.
            while select.select([terminal.master], [], [], 0.2)[0] and pump(0):
                pass
            host.step()
        if timed_out:
            terminal.proc.terminate()
        status = terminal.proc.wait(timeout=10)
    except BaseException:
        terminal.proc.kill()
        raise
    finally:
        os.close(terminal.master)
        os.close(terminal.slave)
    return Result(host, None if timed_out else status, timed_out)


def plain_text(transcript: bytes) -> str:
    """What a host that re-renders left: the text without its CSI, OSC and APC strings and
    with no white space or control characters, so no cursor move can split a word."""
    text = CSI.sub(b"", STRINGS.sub(b"", transcript)).decode("utf-8", "replace")
    return re.sub(r"[\x00-\x20\x7f]+", "", text)


def console_of(match: re.Match[str]) -> Console:
    def handle(text: str) -> int | None:
        return None if text == "none" else int(text, 16)

    return Console(
        int(match["input"], 16),
        int(match["output"], 16),
        int(match["cpin"]),
        int(match["cpout"]),
        handle(match["sin"]),
        handle(match["sout"]),
    )


def escaped(transcript: bytes) -> str:
    """The transcript a line at a time, each as Python writes its bytes."""
    shown = transcript
    omitted = 0
    if len(shown) > DUMP_LIMIT:
        omitted = len(shown) - DUMP_LIMIT
        shown = shown[: DUMP_LIMIT // 2] + shown[-DUMP_LIMIT // 2 :]
    lines = [f"  {line!r}" for line in shown.splitlines(keepends=True)]
    if omitted:
        lines.insert(len(lines) // 2, f"  ... {omitted} bytes omitted ...")
    return "\n".join(lines) or "  (nothing)"


def unknown_queries(transcript: bytes) -> dict[bytes, int]:
    """The host queries the transcript holds that are not the four this script answers or
    reports, each as it was written, and how many times."""
    seen: dict[bytes, int] = {}
    for match in UNKNOWN.finditer(transcript):
        text = match.group()
        if text != ESC + b"[6n":
            seen[text] = seen.get(text, 0) + 1
    return seen


def recorded_hello(recording: str) -> bool:
    """Whether the program's recording, as base64, holds a `hello` it sent."""
    try:
        lines = base64.b64decode(recording, validate=True).decode("utf-8", "replace").splitlines()
    except ValueError:
        return False
    for line in lines:
        try:
            entry = json.loads(line)
        except ValueError:
            continue
        body = entry.get("body") if isinstance(entry, dict) else None
        if (
            entry.get("dir") == "out"
            and entry.get("verb") == "q"
            and isinstance(body, dict)
            and body.get("q") == "hello"
        ):
            return True
    return False


def judge(result: Result, limit_ms: int) -> tuple[list[str], list[str]]:
    """The summary lines, and the conditions that failed."""
    host = result.host
    text = plain_text(host.transcript)
    before = BEFORE.search(text)
    after = AFTER.search(text)
    record = RECORD.search(text)
    through = host.hello is not None
    summary = [
        "hello: "
        + (
            f"reached the terminal as an APC string ({len(host.hello)} bytes): the host passes "
            "output through"
            if through
            else "did not reach the terminal"
        ),
        f"DA1: {host.da1} quer{'y' if host.da1 == 1 else 'ies'} reached the terminal"
        if host.da1
        else "DA1: no query reached the terminal",
        "host queries: "
        + (", ".join(f"{name} x{count}" for name, count in sorted(host.queries.items())) or "none"),
    ]
    for query, count in unknown_queries(host.transcript).items():
        summary.append(f"unknown host query, not answered: {query!r} x{count}")
    summary += [
        "modes before: " + (describe(console_of(before)) if before else "not printed"),
        "modes after: " + (describe(console_of(after)) if after else "not printed"),
    ]
    failed: list[str] = []
    if result.timed_out:
        failed.append("the command did not end within its deadline, and was ended")
    elif result.status != 0:
        failed.append(f"the command ended with status {result.status}, not 0")
    if before is None:
        failed.append("the TERN-CONSOLE-BEFORE line did not arrive")
    if after is None:
        failed.append("the TERN-CONSOLE-AFTER line did not arrive")
    for when, line in (("before", before), ("after", after)):
        if line is None:
            continue
        for stream, handle in (("input", line["sin"]), ("output", line["sout"])):
            if handle == "none":
                failed.append(
                    f"the standard {stream} handle the program inherits is not a console's {when} "
                    "the program ran (GetConsoleMode failed on it): the program's terminal open "
                    "would return not-a-terminal and its console code would not run"
                )
    if before and after:
        first, last = console_of(before), console_of(after)
        if first.input != last.input:
            failed.append(change("input", first.input, last.input, INPUT_FLAGS))
        if first.output != last.output:
            failed.append(change("output", first.output, last.output, OUTPUT_FLAGS))
        if (first.input_page, first.output_page) != (last.input_page, last.output_page):
            failed.append(
                f"the console's code pages are {last.input_page} in, {last.output_page} out "
                f"after, were {first.input_page} in, {first.output_page} out before"
            )
    if after:
        code = after["exit"]
        milliseconds = int(after["ms"])
        summary.append(f"program: exit {code} in {milliseconds} ms")
        if code != "0":
            failed.append(f"the program exited {code}, not 0")
        if through:
            summary.append("path: pass-through; no time limit, the session ran")
        else:
            summary.append(f"path: plain; limit {limit_ms} ms")
            if milliseconds >= limit_ms:
                failed.append(f"the program took {milliseconds} ms, not under {limit_ms} ms")
            elif milliseconds >= HELLO_TIMEOUT_MS:
                summary.append(
                    f"the program took at least the probe's {HELLO_TIMEOUT_MS} ms wait: "
                    "the host probably answered neither the hello nor DA1"
                )
    if record is None:
        summary.append("recording: not printed")
        failed.append("the TERN-CONSOLE-RECORD line did not arrive")
    else:
        sent = recorded_hello(record["b64"])
        summary.append(
            f"recording: {record['bytes']} bytes; the hello the program sent is "
            + ("in it" if sent else "not in it")
        )
        if not sent:
            failed.append(
                "the program's recording (TERN_TSP_RECORD) holds no hello it sent: the program "
                "never opened the terminal, as its recorder opens only after that"
            )
    if through:
        summary.append(
            f"session: surface {'opened' if host.opened else 'not opened'}, "
            f"q {'sent' if host.quit_sent else 'not sent'}, "
            f"close {'arrived' if host.closed else 'not seen'}"
        )
        for condition, ok in (
            ("the surface's open message did not arrive after the hello reply", host.opened),
            ("the surface's close message did not arrive after q", host.closed),
        ):
            if not ok:
                failed.append(condition)
    else:
        wanted = "".join(re.sub(r"\s+", "", line) for line in COUNTER)
        if wanted not in text:
            failed.append(f"the counter's plain text ({' / '.join(COUNTER)}) was not printed")
    return summary, failed


def main(argv: list[str]) -> int:
    if "--" in argv:
        split = argv.index("--")
        options, command = argv[:split], argv[split + 1 :]
    else:
        options, command = argv, []
    parser = argparse.ArgumentParser(
        prog="windows-console-check.py",
        usage="%(prog)s [--timeout SECONDS] [--limit MILLISECONDS] -- COMMAND [ARGUMENT ...]",
        description=(__doc__ or "").split("\n\n")[0],
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=(
            "COMMAND reaches the guest. To run this script alone against a guest, from the "
            "checkout, start the guest, deliver the working tree, build the program there "
            "(the script never builds it), run the check, and stop the guest:\n\n"
            "  mise run vm:windows-start\n"
            "  mise run vm:windows-push\n"
            "  mise run vm:windows-ssh -- swift build --product tty-example "
            "--package-path swift-tern-sdk\n"
            f"  {GUEST_COMMAND}\n"
            "  mise run vm:windows-stop\n\n"
            "Without the program's path the guest's script asks `swift build --show-bin-path` "
            "in its checkout, so `tty-example` must be built there first. `mise run "
            "vm:windows-check` does all of it after its tests.\n\n"
            f"Passes when the program printed the counter as plain text in under {LIMIT_MS} ms: "
            f"the hello reply's {HELLO_TIMEOUT_MS} ms, the undecided input's "
            f"{UNDECIDED_INPUT_MS} ms and the {DRAIN_MS} ms drain after a handshake with no "
            f"answer, and {START_ALLOWANCE_MS} ms to start."
        ),
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=DEADLINE,
        metavar="SECONDS",
        help=f"deadline of the whole command (default {DEADLINE:g})",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=LIMIT_MS,
        metavar="MILLISECONDS",
        help=f"the time the program may take on the plain path (default {LIMIT_MS})",
    )
    args = parser.parse_args(options)
    if not command:
        parser.error("the command that reaches the guest is missing: put it after --")
    try:
        result = run(command, args.timeout)
    except OSError as error:
        print(f"windows-console-check: cannot run {command[0]}: {error}")
        return 1
    summary, failed = judge(result, args.limit)
    print("windows-console-check: what the host did")
    for line in summary:
        print(f"  {line}")
    if failed:
        print("windows-console-check: FAILED")
        for line in failed:
            print(f"  failed: {line}")
        print("transcript (bytes escaped):")
        print(escaped(result.host.transcript))
        return 1
    print("windows-console-check: passed")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
