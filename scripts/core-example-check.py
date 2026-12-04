#!/usr/bin/env python3
"""Run the built `core-example` against a scripted terminal on a pseudo-terminal.

The script plays Tern: it reads the `hello` and DA1 queries, answers them, reads the
surface's open message and first frame, presses `+1` and `Quit` as `action` events, and
checks each frame and the close, the exit status, and that the terminal's modes are what
they were. Every run gives the program the pty as its controlling terminal, as a terminal
emulator's shell does. More runs: one credit and two clicks, DA1 answered alone (the counter
in one line of plain text, keys typed before the answer, a late `hello` reply and escape
sequences that are no keys, a reply cut by the wait running out, a key and a cut reply written
together, a reply of a terminal that cannot draw the view, the terminal going away), `q`,
Control-C, Control-D, the terminal going away, and no terminal at all. Takes the program's path;
`mise run test-scripts` runs it after a build.
"""

from __future__ import annotations

import fcntl
import json
import os
import pty
import select
import signal
import subprocess
import sys
import termios
import time

ESC = b"\x1b"
ST = ESC + b"\\"
DA1_ANSWER = ESC + b"[?62;c"
TIMEOUT = 15.0
ACTIONS = {"plus": "main.buttons.plus", "quit": "main.buttons.quit"}


def message(verb: bytes, body: dict[str, object]) -> bytes:
    """A TSP message as the terminal writes it: an APC string."""
    return ESC + b"_tsp;" + verb + b";" + json.dumps(body, separators=(",", ":")).encode() + ST


def hello_reply(credits: int = 4, kinds: tuple[str, ...] = ("col", "row", "text", "button")) -> bytes:
    """The reply of a terminal that draws `kinds`, every kind the program uses unless said
    otherwise, with `credits`."""
    return message(
        b"r",
        {"r": "hello", "v": 1, "term": "tern", "kinds": list(kinds), "credits": credits},
    )


def action(act: str) -> bytes:
    """The event a click on the button of action `act` sends."""
    return message(b"e", {"ev": "action", "sf": "s1", "id": ACTIONS[act], "act": act})


def ack(sequence: int) -> bytes:
    """The acknowledgement of frames up to `sequence`, which returns credit."""
    return message(b"e", {"ev": "ack", "sf": "s1", "s": sequence})


class Pty:
    """The program on a pseudo-terminal, with the bytes it wrote not yet read."""

    def __init__(self, binary: str, ignore_hangup: bool = False) -> None:
        self.master, self.slave = pty.openpty()
        self.modes = termios.tcgetattr(self.slave)
        slave = self.slave

        def take_controlling_terminal() -> None:
            # Runs in the child after `setsid`: the pty becomes its controlling terminal, as
            # a terminal emulator's shell has it, so a child in another process group is
            # stopped by SIGTTOU when it changes the terminal's modes.
            fcntl.ioctl(slave, termios.TIOCSCTTY, 0)

        # An ignored signal stays ignored through `exec`, so the program inherits this.
        before = signal.signal(signal.SIGHUP, signal.SIG_IGN) if ignore_hangup else None
        self.proc = subprocess.Popen(
            [binary],
            stdin=self.slave,
            stdout=self.slave,
            stderr=self.slave,
            close_fds=True,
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

    def answer_hello(self, credits: int = 4) -> None:
        """Reads the program's `hello` and DA1 queries and answers them as Tern would."""
        query = self.read_until(ESC + b"[c")
        assert query.startswith(ESC + b"_tsp;q;") and b'"q":"hello"' in query, query
        assert query.endswith(ST + ESC + b"[c"), "DA1 follows the hello query: " + repr(query)
        flags = termios.tcgetattr(self.slave)[3]
        assert flags & (termios.ECHO | termios.ICANON) == 0, "raw mode is on while it runs"
        os.write(self.master, hello_reply(credits) + DA1_ANSWER)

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


def check_counter(binary: str) -> None:
    """`+1` redraws with the count, and Quit closes the surface."""
    terminal = Pty(binary)
    terminal.answer_hello()
    opening = terminal.read_message(b"o")
    assert opening["id"] == "s1" and opening["title"] == "Counter", opening
    first = terminal.read_frame(1)
    assert "count: 0" in first and "+1" in first and "Quit" in first, first
    os.write(terminal.master, ack(1) + action("plus"))
    second = terminal.read_frame(2)
    assert "count: 1" in second and "count: 0" not in second, second
    os.write(terminal.master, ack(2) + action("quit"))
    closing = terminal.read_message(b"x")
    assert closing["id"] == "s1", closing
    terminal.finish()


def check_credits(binary: str) -> None:
    """With one credit, a second frame waits for the acknowledgement of the first."""
    terminal = Pty(binary)
    terminal.answer_hello(credits=1)
    terminal.read_message(b"o")
    assert "count: 0" in terminal.read_frame(1)
    os.write(terminal.master, action("plus") + action("plus"))
    time.sleep(0.5)
    terminal.drain()
    assert b"tsp;f;" not in terminal.buffer, "no frame before the acknowledgement"
    os.write(terminal.master, ack(1))
    second = terminal.read_frame(2)
    assert "count: 2" in second, second
    os.write(terminal.master, ack(2) + action("quit"))
    assert terminal.read_message(b"x")["id"] == "s1"
    terminal.finish()


PLAIN_LINE = "count: {}   + - q"


def plain_line(count: int) -> bytes:
    """The line the program rewrites in place in a terminal that is not Tern."""
    return PLAIN_LINE.format(count).encode()


def check_plain_counter(binary: str) -> None:
    """A terminal that answers DA1 alone gets the counter in one line of plain text: `+`
    and `-` change it, `q` ends it with a newline, 0 and the modes restored."""
    terminal = Pty(binary)
    terminal.read_until(ESC + b"[c")
    os.write(terminal.master, DA1_ANSWER)
    terminal.read_until(plain_line(0))
    os.write(terminal.master, b"+")
    terminal.read_until(plain_line(1))
    os.write(terminal.master, b"+")
    terminal.read_until(plain_line(2))
    os.write(terminal.master, b"-")
    terminal.read_until(plain_line(1))
    os.write(terminal.master, b"q")
    rest = terminal.finish()
    assert rest.endswith(b"\r\n") and b"tsp;o;" not in rest, rest
    assert rest.replace(ESC + b"[K", b"").count(ESC) == 0, "no escape sequence but the erase"


def check_plain_keys_before_answer(binary: str) -> None:
    """Keys written before the DA1 answer count once the plain path starts, whether the
    session handed them out in an earlier read or in the read that brought the answer; the
    answer's own bytes are not keys."""
    terminal = Pty(binary)
    terminal.read_until(ESC + b"[c")
    os.write(terminal.master, b"+")
    time.sleep(0.3)
    os.write(terminal.master, b"=" + DA1_ANSWER + b"+")
    terminal.drain()
    assert plain_line(3) in terminal.buffer and plain_line(0) in terminal.buffer, terminal.buffer
    after = terminal.buffer[terminal.buffer.rindex(b"count:") :]
    assert after.startswith(plain_line(3)), after
    os.write(terminal.master, b"\x03")
    rest = terminal.finish()
    assert rest.endswith(b"\r\n"), rest


def plain_terminal(binary: str) -> Pty:
    """The program on the plain path, after the DA1 answer and the first line."""
    terminal = Pty(binary)
    terminal.read_until(ESC + b"[c")
    os.write(terminal.master, DA1_ANSWER)
    terminal.read_until(plain_line(0))
    return terminal


def assert_no_keys(terminal: Pty, *pieces: bytes, counted: int = 0) -> None:
    """The pieces, written one after the other with a pause between them, change nothing
    on the plain path and do not end it: the next `+` gives the count after `counted`, the
    first the program draws, and `q` ends it."""
    for piece in pieces:
        os.write(terminal.master, piece)
        time.sleep(0.3)
    os.write(terminal.master, b"+")
    drawn = terminal.read_until(plain_line(counted + 1))
    assert drawn.count(b"count:") == 1, drawn
    os.write(terminal.master, b"q")
    terminal.finish()


def late_reply() -> bytes:
    """A `hello` reply whose field names hold a `q`, a `-` and an `=`."""
    return message(
        b"r",
        {
            "r": "hello",
            "v": 1,
            "term": "tern",
            "kinds": ["col", "row", "text", "button"],
            "credits": 4,
            "questions": [],
            "reduce-motion": True,
        },
    )


def check_plain_late_reply(binary: str) -> None:
    """A `hello` reply that comes after the wait ran out is a message, not keys: its field
    names hold a `q`, a `-` and an `=`, and none of them counts."""
    terminal = Pty(binary)
    terminal.read_until(ESC + b"[c")
    terminal.read_until(plain_line(0))
    reply = late_reply()
    assert_no_keys(terminal, reply, reply[:20], reply[20:])


def check_plain_cut_reply(binary: str) -> None:
    """A `hello` reply whose start arrives before the wait runs out and whose rest arrives
    after the plain line shows is one message: the `q` of `questions` in the rest does not
    end the program, and the count does not change."""
    terminal = Pty(binary)
    terminal.read_until(ESC + b"[c")
    reply = late_reply()
    os.write(terminal.master, reply[:30])
    terminal.read_until(plain_line(0))
    assert_no_keys(terminal, reply[30:])


def check_plain_key_and_cut_reply(binary: str) -> None:
    """The DA1 answer, a key and the start of a `hello` reply written together: the key
    counts, as it came before the reply, and the reply's rest changes nothing."""
    terminal = Pty(binary)
    terminal.read_until(ESC + b"[c")
    reply = late_reply()
    os.write(terminal.master, DA1_ANSWER + b"+" + reply[:30])
    terminal.read_until(plain_line(1))
    assert_no_keys(terminal, reply[30:], counted=1)


def check_cannot_draw_key_and_cut_event(binary: str) -> None:
    """A reply of a terminal that does not draw every kind the program uses, a key and the
    start of an event written together: the program goes on in plain text, the key counts,
    and the event's rest changes nothing."""
    terminal = Pty(binary)
    terminal.read_until(ESC + b"[c")
    event = ack(1)
    os.write(terminal.master, hello_reply(kinds=("col", "text")) + b"+" + event[:20])
    terminal.read_until(plain_line(1))
    assert_no_keys(terminal, event[20:], counted=1)


def check_plain_escape_sequences(binary: str) -> None:
    """An arrow key and the text of an OSC, a DCS and a bracketed string change nothing."""
    assert_no_keys(
        plain_terminal(binary),
        ESC + b"[A",
        ESC + b"]0;q+-" + ST,
        ESC + b"]0;q+-q" + b"\x07",
        ESC + b"P+q-" + ST,
        ESC + b"[200~" + ESC + b"[201~",
        ESC + b"q",
    )


def check_plain_cut_sequences(binary: str) -> None:
    """A sequence cut across two writes changes nothing, wherever it is cut."""
    assert_no_keys(
        plain_terminal(binary),
        ESC,
        b"[1",
        b" q",
        ESC + b"]0;q+",
        b"-q" + ST[:1],
        ST[1:],
        ESC + b"P-",
        b"+" + b"\x07",
    )


def check_plain_end_of_input(binary: str) -> None:
    """When the terminal goes away on the plain path, the program ends with 0."""
    terminal = Pty(binary, ignore_hangup=True)
    terminal.read_until(ESC + b"[c")
    os.write(terminal.master, DA1_ANSWER)
    terminal.read_until(plain_line(0))
    os.close(terminal.slave)
    os.close(terminal.master)
    assert terminal.proc.wait(timeout=TIMEOUT) == 0, "the program exits 0"


def check_key(binary: str, key: bytes) -> None:
    """`q`, Control-C and Control-D close the surface."""
    terminal = Pty(binary)
    terminal.answer_hello()
    terminal.read_message(b"o")
    terminal.read_frame(1)
    os.write(terminal.master, key)
    assert terminal.read_message(b"x")["id"] == "s1"
    terminal.finish()


def check_end_of_input(binary: str) -> None:
    """When the terminal goes away, and the hang-up does not end the program, standard
    input ends and the program exits; the terminal is gone, so its status is all that
    is left to check. A refused write at the close is not a failure, so it is 0."""
    terminal = Pty(binary, ignore_hangup=True)
    terminal.answer_hello()
    terminal.read_message(b"o")
    terminal.read_frame(1)
    os.close(terminal.slave)
    os.close(terminal.master)
    assert terminal.proc.wait(timeout=TIMEOUT) == 0, "the program exits 0"


def check_no_terminal(binary: str) -> None:
    """With no terminal on standard input, the plain line and 0."""
    done = subprocess.run(
        [binary], stdin=subprocess.DEVNULL, capture_output=True, timeout=TIMEOUT, check=False
    )
    assert done.returncode == 0 and done.stdout == b"count: 0\n", done


def main() -> None:
    binary = sys.argv[1]
    for name, run in [
        ("the counter", lambda: check_counter(binary)),
        ("credits", lambda: check_credits(binary)),
        ("plain counter", lambda: check_plain_counter(binary)),
        ("plain keys before the answer", lambda: check_plain_keys_before_answer(binary)),
        ("plain late reply", lambda: check_plain_late_reply(binary)),
        ("plain cut reply", lambda: check_plain_cut_reply(binary)),
        ("plain key and cut reply", lambda: check_plain_key_and_cut_reply(binary)),
        ("cannot draw, key and cut event", lambda: check_cannot_draw_key_and_cut_event(binary)),
        ("plain escape sequences", lambda: check_plain_escape_sequences(binary)),
        ("plain cut sequences", lambda: check_plain_cut_sequences(binary)),
        ("plain end of input", lambda: check_plain_end_of_input(binary)),
        ("q", lambda: check_key(binary, b"q")),
        ("Control-C", lambda: check_key(binary, b"\x03")),
        ("Control-D", lambda: check_key(binary, b"\x04")),
        ("end of input", lambda: check_end_of_input(binary)),
        ("no terminal", lambda: check_no_terminal(binary)),
    ]:
        run()
        print(f"ok: {name}")


if __name__ == "__main__":
    main()
