#!/usr/bin/env python3
"""Run the built `tty-example` against a scripted terminal on a pseudo-terminal.

The script plays Tern to a program on `TernSDK`, on a pty that is the program's controlling
terminal: it answers the `hello` query and DA1, reads the surface's open message and first
frame, clicks `+1` and `Quit`, and checks the redraw, the close, the exit status, the modes
`TernSDK` turns on and off, and the terminal's own modes. More runs: DA1 answered alone (the
counter as plain text, nothing of the protocol after the probe), `q`, Control-C, Control-D,
an error inside the loop (reported once the terminal is as it was), the terminal going away,
no terminal at all, a recording named by `TERN_TSP_RECORD`, and a first frame larger than the
`apc` limit the `hello` reply names, which arrives in chunks back to back and joins to the
frame an unchunked run sends. Takes the program's path; `mise run test-scripts` runs it after
a build.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import termios
import time

from scripted_terminal import DA1_ANSWER, ESC, ST, TIMEOUT, Pty, ack, message

# What `connect` reads of the environment, which the runs set themselves.
ENVIRONMENT = {
    name: value
    for name, value in os.environ.items()
    if name
    not in ("STY", "TERN_TSP", "TERN_TSP_RECORD", "TMUX", "TMUX_PANE", "TTY_EXAMPLE_BODY_BYTES", "ZELLIJ")
}
MODES_ON = ESC + b"[?2004h" + ESC + b"[>1u"
MODES_OFF = ESC + b"[<u" + ESC + b"[?2004l"
PLAIN = b"count: 0\n[+1] [Quit]\n"
BODY_BYTES = 10_000
APC_LIMIT = 4_096



def click(button: str) -> bytes:
    """The event a click on the counter's button `button` sends."""
    return message(b"e", {"ev": "action", "sf": "s1", "id": f"main.buttons.{button}", "act": "click"})


def start(
    binary: str, ignore_hangup: bool = False, apc: int = 65_536, stderr: int | None = None, **environment: str
) -> Pty:
    """The program after the `hello` reply, which names `apc`, and the DA1 answer, with its
    modes on and its surface open."""
    terminal = Pty(binary, ignore_hangup=ignore_hangup, environment=ENVIRONMENT | environment, stderr=stderr)
    terminal.answer_hello(apc=apc)
    assert terminal.read_until(ESC + b"_tsp;o;").startswith(MODES_ON), "the modes are on before the open"
    opening = json.loads(terminal.read_until(ST)[: -len(ST)])
    assert opening["id"] == "s1" and opening["title"] == "Counter", opening
    return terminal


def read_first_frame(terminal: Pty) -> list[bytes]:
    """The first frame's strings, one for each chunk, up to the last; each chunk after the
    first follows the one before it with nothing between."""
    terminal.read_until(ESC + b"_tsp;f;")
    strings = [terminal.read_until(ST)[: -len(ST)]]
    while strings[-1].startswith(b"c=") and b";m=1;" in strings[-1]:
        start = ESC + b"_tsp;f;" + strings[0].split(b";", 1)[0] + b";"
        deadline = time.monotonic() + TIMEOUT
        while len(terminal.buffer) < len(start):
            terminal.fill(deadline)
        assert terminal.buffer.startswith(start), "the next chunk follows: " + repr(terminal.buffer[:40])
        terminal.read_until(ESC + b"_tsp;f;")
        strings.append(terminal.read_until(ST)[: -len(ST)])
    return strings


def close(terminal: Pty, write: bytes) -> None:
    """Writes `write`, which ends the counter, and checks the close: the surface's `x`, the
    modes off, 0 and the terminal's modes as they were."""
    os.write(terminal.master, write)
    closing = terminal.read_message(b"x")
    assert closing["id"] == "s1", closing
    rest = terminal.finish()
    assert rest.startswith(MODES_OFF), "the modes are off after the close: " + repr(rest)


def check_counter(binary: str) -> None:
    """`+1` redraws with the count, and Quit closes the surface."""
    terminal = start(binary)
    first = terminal.read_frame(1)
    assert "count: 0" in first and "+1" in first and "Quit" in first, first
    os.write(terminal.master, ack(1) + click("plus"))
    second = terminal.read_frame(2)
    assert "count: 1" in second and "count: 0" not in second, second
    close(terminal, ack(2) + click("quit"))


def check_plain(binary: str) -> None:
    """A terminal that answers DA1 alone gets the counter as plain text, 0, and nothing of
    the protocol after the probe."""
    terminal = Pty(binary, environment=ENVIRONMENT)
    terminal.read_until(ESC + b"[c")
    os.write(terminal.master, DA1_ANSWER)
    rest = terminal.finish()
    assert rest == PLAIN.replace(b"\n", b"\r\n"), rest


def check_key(binary: str, key: bytes) -> None:
    """`q`, Control-C and Control-D close the surface."""
    terminal = start(binary)
    terminal.read_frame(1)
    close(terminal, key)


def check_error(binary: str) -> None:
    """An error inside the loop (`+` after Tern closed the surface, which the program cannot
    draw on) is written after the session's close: the modes off and the terminal's modes as
    they were, then the message, then 1."""
    terminal = start(binary)
    terminal.read_frame(1)
    os.write(terminal.master, ack(1) + message(b"e", {"ev": "gone", "ids": ["s1"]}) + b"+")
    before = terminal.read_until(b"tty-example: ")
    assert MODES_OFF in before, "the modes are off before the error: " + repr(before)
    # The kernel sets PENDIN while input typed in raw mode waits to be read again in
    # canonical mode; it is the kernel's note, not a mode the program set.
    modes = termios.tcgetattr(terminal.master)
    modes[3] &= ~termios.PENDIN
    assert modes == terminal.modes, "the terminal's modes are back before the error"
    # The line's end became CR LF: output processing, which raw mode turns off, was on
    # when the program wrote the message.
    reported = terminal.read_until(b"\n")
    assert reported.endswith(b"\r\n"), "the error is written to the terminal as it was: " + repr(reported)
    terminal.wait_for_exit(1)
    os.close(terminal.master)
    os.close(terminal.slave)


def check_end_of_input(binary: str) -> None:
    """When the terminal goes away, and the hang-up does not end the program, its input
    ends and it closes the session: the close's first write is refused, which `close()`
    throws, and the program reports it with 1."""
    read, write = os.pipe()
    terminal = start(binary, ignore_hangup=True, stderr=write)
    os.close(write)
    terminal.read_frame(1)
    os.close(terminal.slave)
    os.close(terminal.master)
    assert terminal.proc.wait(timeout=TIMEOUT) == 1, "the program exits 1"
    with os.fdopen(read, "rb") as errors:
        reported = errors.read().decode()
    assert reported.startswith("tty-example: ") and "Step.write" in reported, reported


def check_no_terminal(binary: str) -> None:
    """With no terminal on standard input, the plain counter and 0; a body size that is not
    a count of bytes is ignored."""
    for size in (None, "-1", "x"):
        environment = ENVIRONMENT if size is None else ENVIRONMENT | {"TTY_EXAMPLE_BODY_BYTES": size}
        done = subprocess.run(
            [binary], stdin=subprocess.DEVNULL, capture_output=True, env=environment, timeout=TIMEOUT, check=False
        )
        assert done.returncode == 0 and done.stdout == PLAIN, (size, done)


def check_recording(binary: str) -> None:
    """`TERN_TSP_RECORD` names a file that holds the session's messages, both ways, in the
    order they went."""
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "session.jsonl")
        terminal = start(binary, TERN_TSP_RECORD=path)
        terminal.read_frame(1)
        os.write(terminal.master, ack(1) + click("plus"))
        terminal.read_frame(2)
        close(terminal, ack(2) + click("quit"))
        with open(path, encoding="utf-8") as file:
            lines = [json.loads(line) for line in file]
    seen = [(line["dir"], line["verb"], line["body"].get("q") or line["body"].get("ev")) for line in lines]
    assert seen == [
        ("out", "q", "hello"),
        ("in", "r", None),
        ("out", "o", None),
        ("out", "f", None),
        ("in", "e", "ack"),
        ("in", "e", "action"),
        ("out", "f", None),
        ("in", "e", "ack"),
        ("in", "e", "action"),
        ("out", "x", None),
    ], seen
    assert lines[1]["body"]["r"] == "hello" and lines[1]["body"]["apc"] == 65_536, lines[1]


def first_frame_of_large_body(binary: str, apc: int) -> list[bytes]:
    """The first frame's strings when the page holds a text of `BODY_BYTES` bytes and the
    `hello` reply names `apc`."""
    terminal = start(binary, apc=apc, TTY_EXAMPLE_BODY_BYTES=str(BODY_BYTES))
    strings = read_first_frame(terminal)
    close(terminal, b"q")
    return strings


def check_large_body(binary: str) -> None:
    """A first frame over the `apc` limit goes out in chunks of at most the limit, back to
    back, and joins to the frame an unchunked run sends."""
    (whole,) = first_frame_of_large_body(binary, apc=65_536)
    frame = json.loads(whole)
    assert frame["s"] == 1 and "abcdefghijklmnopqrstuvwxyz" * 3 in whole.decode(), frame
    chunks = first_frame_of_large_body(binary, apc=APC_LIMIT)
    assert len(chunks) == -(-len(whole) // APC_LIMIT), f"{len(chunks)} chunks of a {len(whole)}-byte body"
    chunk_id = chunks[0].split(b";", 1)[0]
    assert chunk_id.startswith(b"c="), chunks[0][:40]
    bodies = []
    for chunk in chunks[:-1]:
        assert chunk.startswith(chunk_id + b";m=1;"), chunk[:40]
        bodies.append(chunk[len(chunk_id + b";m=1;") :])
    assert chunks[-1].startswith(chunk_id + b";") and b"m=1;" not in chunks[-1][:40], chunks[-1][:40]
    bodies.append(chunks[-1][len(chunk_id + b";") :])
    assert all(len(body) <= APC_LIMIT for body in bodies), [len(body) for body in bodies]
    assert json.loads(b"".join(bodies)) == frame, "the chunks join to the unchunked frame"


def main() -> None:
    binary = sys.argv[1]
    for name, run in [
        ("the counter", lambda: check_counter(binary)),
        ("plain", lambda: check_plain(binary)),
        ("q", lambda: check_key(binary, b"q")),
        ("Control-C", lambda: check_key(binary, b"\x03")),
        ("Control-D", lambda: check_key(binary, b"\x04")),
        ("error", lambda: check_error(binary)),
        ("end of input", lambda: check_end_of_input(binary)),
        ("no terminal", lambda: check_no_terminal(binary)),
        ("recording", lambda: check_recording(binary)),
        ("large body", lambda: check_large_body(binary)),
    ]:
        run()
        print(f"ok: {name}")


if __name__ == "__main__":
    main()
