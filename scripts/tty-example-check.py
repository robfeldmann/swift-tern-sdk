#!/usr/bin/env python3
"""Run the built `tty-example` against a scripted terminal on a pseudo-terminal.

The script plays Tern to a program on `TernSDK`, on a pty that is the program's controlling
terminal: it answers the `hello` query and DA1, reads the surface's open message and first
frame, clicks `+1` and `Quit`, and checks the redraw, the close, the exit status, the modes
`TernSDK` turns on and off, and the terminal's own modes. More runs: DA1 answered alone (the
counter as plain text, nothing of the protocol after the probe), `q`, Control-C, Control-D,
the terminal going away, no terminal at all, a recording named by `TERN_TSP_RECORD`, and a
first frame larger than the `apc` limit the `hello` reply names, which arrives chunked and
joins to the frame an unchunked run sends. Takes the program's path; `mise run test-scripts`
runs it after a build.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile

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


def hello_reply(apc: int = 65_536) -> bytes:
    """The reply of a terminal that draws every kind the counter uses, with `apc`."""
    return message(
        b"r",
        {"r": "hello", "v": 1, "term": "tern", "kinds": ["button", "col", "row", "text"], "apc": apc, "credits": 4},
    )


def click(button: str) -> bytes:
    """The event a click on the counter's button `button` sends."""
    return message(b"e", {"ev": "action", "sf": "s1", "id": f"main.buttons.{button}", "act": "click"})


def start(binary: str, ignore_hangup: bool = False, apc: int = 65_536, **environment: str) -> Pty:
    """The program after the `hello` reply and DA1 answer, with its modes on and its
    surface open."""
    terminal = Pty(binary, ignore_hangup=ignore_hangup, environment=ENVIRONMENT | environment)
    query = terminal.read_until(ESC + b"[c")
    assert query.startswith(ESC + b"_tsp;q;") and b'"q":"hello"' in query, query
    assert query.endswith(ST + ESC + b"[c"), "DA1 follows the hello query: " + repr(query)
    os.write(terminal.master, hello_reply(apc) + DA1_ANSWER)
    assert terminal.read_until(ESC + b"_tsp;o;").startswith(MODES_ON), "the modes are on before the open"
    opening = json.loads(terminal.read_until(ST)[: -len(ST)])
    assert opening["id"] == "s1" and opening["title"] == "Counter", opening
    return terminal


def read_first_frame(terminal: Pty) -> list[bytes]:
    """The first frame's strings, one for each chunk, up to the last."""
    strings = []
    while True:
        terminal.read_until(ESC + b"_tsp;f;")
        strings.append(terminal.read_until(ST)[: -len(ST)])
        if not strings[-1].startswith(b"c=") or b";m=1;" not in strings[-1]:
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


def check_end_of_input(binary: str) -> None:
    """When the terminal goes away, and the hang-up does not end the program, its input
    ends and it exits; the close's writes are refused, which the program reports with 1."""
    terminal = start(binary, ignore_hangup=True)
    terminal.read_frame(1)
    os.close(terminal.slave)
    os.close(terminal.master)
    assert terminal.proc.wait(timeout=TIMEOUT) == 1, "the program exits 1"


def check_no_terminal(binary: str) -> None:
    """With no terminal on standard input, the plain counter and 0."""
    done = subprocess.run(
        [binary], stdin=subprocess.DEVNULL, capture_output=True, env=ENVIRONMENT, timeout=TIMEOUT, check=False
    )
    assert done.returncode == 0 and done.stdout == PLAIN, done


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
        ("end of input", lambda: check_end_of_input(binary)),
        ("no terminal", lambda: check_no_terminal(binary)),
        ("recording", lambda: check_recording(binary)),
        ("large body", lambda: check_large_body(binary)),
    ]:
        run()
        print(f"ok: {name}")


if __name__ == "__main__":
    main()
