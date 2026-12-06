"""Tern played by a script: a program on a pseudo-terminal that is its controlling
terminal, and the messages a terminal writes to it. `core-example-check.py` and
`tty-example-check.py` drive their programs with it.
"""

from __future__ import annotations

import fcntl
import json
import os
import pty
import re
import select
import signal
import struct
import subprocess
import termios
import time

ESC = b"\x1b"
ST = ESC + b"\\"
DA1_ANSWER = ESC + b"[?62;c"
TIMEOUT = 15.0


def message(verb: bytes, body: dict[str, object]) -> bytes:
    """A TSP message as the terminal writes it: an APC string."""
    return ESC + b"_tsp;" + verb + b";" + json.dumps(body, separators=(",", ":")).encode() + ST


def osc_message(verb: bytes, body: dict[str, object]) -> bytes:
    """A TSP message as Tern writes it into a Windows ConPTY: an OSC 877 string, the body's
    U+0080 to U+009F as their JSON escapes, since a C1 code point would end the string."""
    text = json.dumps(body, separators=(",", ":"), ensure_ascii=False)
    text = re.sub(r"[\u0080-\u009f]", lambda match: f"\\u{ord(match.group()):04x}", text)
    return ESC + b"]877;tsp;" + verb + b";" + text.encode() + ST


def hello_body(
    credits: int = 4, kinds: tuple[str, ...] = ("col", "row", "text", "button"), apc: int | None = None
) -> dict[str, object]:
    """The body of the reply of a terminal that draws `kinds`, every kind the program uses
    unless said otherwise, with `credits`, and with `apc`, the largest APC string it takes,
    when given."""
    body: dict[str, object] = {"r": "hello", "v": 1, "term": "tern", "kinds": list(kinds), "credits": credits}
    if apc is not None:
        body["apc"] = apc
    return body


def hello_reply(
    credits: int = 4, kinds: tuple[str, ...] = ("col", "row", "text", "button"), apc: int | None = None
) -> bytes:
    """The reply of a terminal that draws `kinds` (see `hello_body`), as an APC string."""
    return message(b"r", hello_body(credits, kinds, apc))


def ack(sequence: int) -> bytes:
    """The acknowledgement of frames up to `sequence`, which returns credit."""
    return message(b"e", {"ev": "ack", "sf": "s1", "s": sequence})


class Pty:
    """The program on a pseudo-terminal, with the bytes it wrote not yet read."""

    def __init__(
        self,
        binary: str,
        ignore_hangup: bool = False,
        environment: dict[str, str] | None = None,
        stderr: int | None = None,
        arguments: tuple[str, ...] = (),
        size: tuple[int, int] | None = None,
    ) -> None:
        """`stderr` is where the program's standard error goes, the pty unless given;
        `arguments` follow the program's path, and `size` is the pty's rows and columns."""
        self.master, self.slave = pty.openpty()
        self.modes = termios.tcgetattr(self.slave)
        if size is not None:
            fcntl.ioctl(self.slave, termios.TIOCSWINSZ, struct.pack("HHHH", *size, 0, 0))
        slave = self.slave

        def take_controlling_terminal() -> None:
            # Runs in the child after `setsid`: the pty becomes its controlling terminal, as
            # a terminal emulator's shell has it, so a child in another process group is
            # stopped by SIGTTOU when it changes the terminal's modes.
            fcntl.ioctl(slave, termios.TIOCSCTTY, 0)

        # An ignored signal stays ignored through `exec`, so the program inherits this.
        before = signal.signal(signal.SIGHUP, signal.SIG_IGN) if ignore_hangup else None
        self.proc = subprocess.Popen(
            [binary, *arguments],
            stdin=self.slave,
            stdout=self.slave,
            stderr=self.slave if stderr is None else stderr,
            close_fds=True,
            env=environment,
            start_new_session=True,
            preexec_fn=take_controlling_terminal,
        )
        if before is not None:
            signal.signal(signal.SIGHUP, before)
        self.buffer = b""

    def fill(self, deadline: float) -> None:
        """Reads what the program wrote, or fails when the deadline passes."""
        if select.select([self.master], [], [], max(0.0, deadline - time.monotonic()))[0] == []:
            raise AssertionError(f"timed out; the program wrote so far: {self.buffer!r}")
        self.buffer += os.read(self.master, 65536)

    def read_until(self, needle: bytes) -> bytes:
        """Everything the program writes up to and including `needle`."""
        deadline = time.monotonic() + TIMEOUT
        while needle not in self.buffer:
            self.fill(deadline)
        end = self.buffer.index(needle) + len(needle)
        taken, self.buffer = self.buffer[:end], self.buffer[end:]
        return taken

    def read_message(self, verb: bytes) -> dict[str, object]:
        """The body of the next message of `verb`; what comes before it is dropped."""
        start = ESC + b"_tsp;" + verb + b";"
        self.read_until(start)
        body = self.read_until(ST)[: -len(ST)]
        return json.loads(body)

    def read_frame(self, sequence: int) -> str:
        """The next frame, which must be number `sequence`, as JSON text."""
        frame = self.read_message(b"f")
        assert frame["sf"] == "s1" and frame["s"] == sequence, frame
        return json.dumps(frame, ensure_ascii=False)

    def answer_hello(self, credits: int = 4, apc: int | None = None) -> None:
        """Reads the program's `hello` and DA1 queries and answers them as Tern would."""
        query = self.read_until(ESC + b"[c")
        assert query.startswith(ESC + b"_tsp;q;") and b'"q":"hello"' in query, query
        assert query.endswith(ST + ESC + b"[c"), "DA1 follows the hello query: " + repr(query)
        flags = termios.tcgetattr(self.slave)[3]
        assert flags & (termios.ECHO | termios.ICANON) == 0, "raw mode is on while it runs"
        os.write(self.master, hello_reply(credits, apc=apc) + DA1_ANSWER)

    def drain(self, wait: float = 0.2) -> None:
        """Reads what the program wrote that is not read yet, up to the pty's hang-up."""
        while select.select([self.master], [], [], wait)[0]:
            try:
                data = os.read(self.master, 65536)
            except OSError:
                return
            if not data:
                return
            self.buffer += data

    def wait_for_exit(self, status: int) -> None:
        """Waits for the program to exit with `status`, reading what it writes, as a
        terminal does: a pty does not let its last user go until its output is read."""
        deadline = time.monotonic() + TIMEOUT
        while self.proc.poll() is None:
            assert time.monotonic() < deadline, f"the program did not exit: {self.buffer!r}"
            self.drain(0.05)
        assert self.proc.returncode == status, f"the program exits {status}: {self.proc.returncode}"

    def finish(self) -> bytes:
        """Waits for the exit, which is 0 with the terminal's modes as they were."""
        self.wait_for_exit(0)
        self.drain()
        assert termios.tcgetattr(self.master) == self.modes, "the terminal's modes are restored"
        rest, self.buffer = self.buffer, b""
        os.close(self.master)
        os.close(self.slave)
        return rest
