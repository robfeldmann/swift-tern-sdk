#!/usr/bin/env python3
"""Run `tty-example.exe` in a headless Tern in the Windows guest and judge what it did.

Takes the command that reaches the guest after `--`: `scripts/windows-tern-check.ps1` over
`ssh`, which starts `tern serve` with state of its own, drives it with `tern ctl` and prints
what Tern and the program did in marked sections (the PowerShell script says which). This
script reads them and passes when:

- `tern serve` answered on its control endpoint, with no sign-in and no desktop;
- the hello probe in Tern's pane got the reply to `hello` (`"r":"hello"`) as OSC 877 (`ESC ] 877 ; tsp ; r ;`),
  the form the reference's transport page gives for a ConPTY, and no APC string;
- the program's recording (`TERN_TSP_RECORD`) holds the `hello` it sent, the reply that
  arrived, the surface it opened and the close it sent;
- `tern ctl tree` showed the counter at 0, and at 1 after `tern ctl key +`, which reached
  the program as the input the SDK reads: its recording holds the frame that drew 1;
- after `tern ctl key q` the program exited 0, with the console's modes and code pages the
  same after as before, and the standard handles consoles' both times;
- every process the run started was ended with `tern serve` (none was left for the script to
  end) and the run's folder was removed;
- the command ended 0.

The summary is always printed, with the evidence for each condition. Nothing here is part
of the gate or of CI, which have no Tern: `mise run vm:windows-tern-check` runs it.
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import re
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location("windows_console_check", HERE / "windows-console-check.py")
assert _spec and _spec.loader
console = importlib.util.module_from_spec(_spec)
sys.path.insert(0, str(HERE))
_spec.loader.exec_module(console)

DEADLINE = 900.0  # the whole command: Tern's start on the CPU takes minutes in the guest
SECTION = re.compile(r"^TERN-CHECK-BEGIN;(?P<name>[a-z-]+);\r?\n(?P<body>.*?)^TERN-CHECK-END;(?P=name);", re.MULTILINE | re.DOTALL)
STEP = re.compile(r"^TERN-CHECK-STEP;(?P<name>[a-z-]+);ok=(?P<ok>true|false);ms=(?P<ms>\d+);", re.MULTILINE)
STEPS = ("serve", "ready", "hello-probe", "surface", "key", "quit")
# The hello reply as the probe shows it, escaped as Python escapes bytes.
OSC_REPLY = re.compile(r"\\x1b\]877;tsp;r;(?P<body>\{.*?\})(?:\\x1b\\\\|\\x07)")
APC = "\\x1b_tsp;"
DA1 = re.compile(r"\\x1b\[\?[0-9;]*c")
# What the probe escaped: a backslash, a code point below 256 or one above.
ESCAPE = re.compile(r"\\(?:\\|x([0-9a-f]{2})|u([0-9a-f]{4}))")
# A path in the guest names its user; the summary keeps only its last component.
GUEST_PATH = re.compile(r"(?P<key>exe|folder)=[A-Za-z]:\\(?:[^\\;\s]*\\)*(?P<name>[^\\;\s]*)")
EXCERPT = 240


@dataclass
class Output:
    """What the guest's script printed: its sections and its steps."""

    sections: dict[str, str] = field(default_factory=dict)
    steps: dict[str, tuple[bool, int]] = field(default_factory=dict)


def parse(text: str) -> Output:
    text = text.replace("\r\n", "\n")
    output = Output()
    for match in SECTION.finditer(text):
        output.sections[match["name"]] = match["body"]
    for match in STEP.finditer(text):
        output.steps[match["name"]] = (match["ok"] == "true", int(match["ms"]))
    return output


def recording(text: str) -> list[dict]:
    """The recording's entries, its lines that are JSON objects."""
    entries = []
    for line in text.splitlines():
        try:
            entry = json.loads(line)
        except ValueError:
            continue
        if isinstance(entry, dict):
            entries.append(entry)
    return entries


def excerpt(value: object) -> str:
    text = value if isinstance(value, str) else json.dumps(value, separators=(",", ":"))
    return text if len(text) <= EXCERPT else text[:EXCERPT] + "…"


def holds_text(value: object, text: str) -> bool:
    """Whether `value`, a message's body, holds the string `text` itself anywhere."""
    if isinstance(value, str):
        return value == text
    if isinstance(value, dict):
        return any(holds_text(item, text) for item in value.values())
    if isinstance(value, list):
        return any(holds_text(item, text) for item in value)
    return False


def unescape(text: str) -> str:
    """The probe's text as it read it: its escapes undone."""
    return ESCAPE.sub(lambda match: chr(int(match[1] or match[2], 16)) if match[1] or match[2] else "\\", text)


def unnamed(text: str) -> str:
    """`text` with each guest path cut to its last component."""
    return GUEST_PATH.sub(lambda match: f"{match['key']}={match['name']}", text)


def hello_reply(body: str) -> bool:
    try:
        reply = json.loads(unescape(body))
    except ValueError:
        return False
    return isinstance(reply, dict) and reply.get("r") == "hello"


def elements(text: str, shown: str) -> list[str]:
    """The innermost JSON objects of `tern ctl tree` or `dump` whose text is `shown`."""
    return re.findall(r'\{[^{}]*"text":"' + re.escape(shown) + r'"[^{}]*\}', text)


def judge(output: Output, status: int | None) -> tuple[list[str], list[str]]:
    """The summary lines, with the evidence, and the conditions that failed."""
    summary: list[str] = []
    failed: list[str] = []
    sections = output.sections
    if "tern" in sections:
        summary.append("tern: " + unnamed(" ".join(sections["tern"].split())))
    for name in STEPS:
        if name in output.steps:
            ok, ms = output.steps[name]
            summary.append(f"step {name}: {'ok' if ok else 'FAILED'} in {ms} ms")
            if not ok:
                failed.append(f"the step {name} failed")
        else:
            summary.append(f"step {name}: not run")
            failed.append(f"the step {name} did not run")

    probe = sections.get("hello-probe", "")
    replies = list(OSC_REPLY.finditer(probe))
    reply = next((match for match in replies if hello_reply(match["body"])), None)
    if reply:
        summary.append(f"hello probe: the reply arrived as OSC 877: {excerpt(reply.group(0))}")
        da1 = DA1.search(probe, reply.end())
        summary.append(
            f"hello probe: DA1 answered after it: {da1.group(0)}" if da1 else "hello probe: no DA1 answer after it"
        )
    else:
        summary.append(f"hello probe: {excerpt(probe.strip()) or 'nothing read'}")
        failed.append("the hello probe read no reply to hello as OSC 877")
    if APC in probe:
        failed.append("the hello probe read an APC string, which a ConPTY's input parser drops")

    entries = recording(sections.get("record", ""))
    summary.append(f"recording: {len(entries)} messages")

    def first(direction: str, verb: str, test=lambda body: True) -> dict | None:
        for entry in entries:
            body = entry.get("body")
            if entry.get("dir") == direction and entry.get("verb") == verb and test(body):
                return entry
        return None

    wanted = (
        ("the hello the program sent", "out", "q", lambda body: isinstance(body, dict) and body.get("q") == "hello"),
        ("the hello reply that arrived", "in", "r", lambda body: isinstance(body, dict) and body.get("r") == "hello"),
        ("the surface the program opened", "out", "o", lambda body: True),
        ("the close the program sent", "out", "x", lambda body: True),
    )
    for what, direction, verb, test in wanted:
        entry = first(direction, verb, test)
        if entry:
            summary.append(f"recording, {what}: {excerpt(entry)}")
        else:
            failed.append(f"the program's recording holds no {what} ({direction} {verb})")
    for entry in entries:
        if entry.get("dir") == "in" and entry.get("verb") == "e":
            summary.append(f"recording, an event that arrived: {excerpt(entry)}")
    # A key is not a protocol message, so the recording shows it by the frame it caused.
    moved = first("out", "f", lambda body: holds_text(body, "count: 1"))
    if moved:
        summary.append(f"recording, the frame the key caused: {excerpt(moved)}")
    else:
        failed.append("the program's recording holds no frame that drew count: 1")

    before = elements(sections.get("tree-before", ""), "count: 0")
    after = elements(sections.get("tree-after", ""), "count: 1")
    summary.append("tree before the key: " + (" | ".join(before) or "no counter at 0"))
    summary.append("tree after the key: " + (" | ".join(after) or "no counter at 1"))
    if not before:
        failed.append("tern ctl tree never showed the counter at 0")
    if not after:
        failed.append("tern ctl tree never showed the counter at 1 after tern ctl key +")

    report = sections.get("report", "")
    first_line = console.BEFORE.search(report)
    last_line = console.AFTER.search(report)
    summary.append("modes before: " + (console.describe(console.console_of(first_line)) if first_line else "not written"))
    summary.append("modes after: " + (console.describe(console.console_of(last_line)) if last_line else "not written"))
    if first_line is None or last_line is None:
        failed.append("the console check's report does not hold both marked lines")
    else:
        start, end = console.console_of(first_line), console.console_of(last_line)
        summary.append(f"program: exit {last_line['exit']} in {last_line['ms']} ms")
        if last_line["exit"] != "0":
            failed.append(f"the program exited {last_line['exit']}, not 0")
        for when, state in (("before", start), ("after", end)):
            if state.std_input is None or state.std_output is None:
                failed.append(f"a standard handle the program inherits is not a console's {when} it ran")
        if start.input != end.input:
            failed.append(console.change("input", start.input, end.input, console.INPUT_FLAGS))
        if start.output != end.output:
            failed.append(console.change("output", start.output, end.output, console.OUTPUT_FLAGS))
        if (start.input_page, start.output_page) != (end.input_page, end.output_page):
            failed.append(
                f"the console's code pages are {end.input_page} in, {end.output_page} out after, "
                f"were {start.input_page} in, {start.output_page} out before"
            )

    if "left-running" in sections:
        left = [line.strip() for line in sections["left-running"].splitlines() if line.strip()]
        summary.append("ended after Tern quit: " + (", ".join(left) if left else "nothing was left running"))
        if left:
            failed.append("processes the run started were still running after Tern quit: " + ", ".join(left))
    else:
        failed.append("the script did not say what was left running")
    cleanup = sections.get("cleanup", "")
    summary.append("cleanup: " + (unnamed(cleanup.strip()) or "not reported"))
    if "cleanup-error" in sections:
        errors = " ".join(sections["cleanup-error"].split())
        summary.append("cleanup error: " + errors)
        failed.append("the cleanup hit an error: " + errors)
    if not re.search(r"^removed=true;", cleanup, re.MULTILINE):
        failed.append("the run's folder was not removed" if "removed=false" in cleanup else "the script did not say whether the run's folder was removed")
    if status is None:
        failed.append("the command did not end within its deadline, and was ended")
    elif status != 0:
        failed.append(f"the command ended with status {status}, not 0")
    return summary, failed


def main(argv: list[str]) -> int:
    if "--" in argv:
        split = argv.index("--")
        options, command = argv[:split], argv[split + 1 :]
    else:
        options, command = argv, []
    parser = argparse.ArgumentParser(
        prog="windows-tern-check.py",
        usage="%(prog)s [--timeout SECONDS] -- COMMAND [ARGUMENT ...]",
        description=(__doc__ or "").split("\n\n")[0],
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="COMMAND reaches the guest; `mise run vm:windows-tern-check` gives it.",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=DEADLINE,
        metavar="SECONDS",
        help=f"deadline of the whole command (default {DEADLINE:g})",
    )
    args = parser.parse_args(options)
    if not command:
        parser.error("the command that reaches the guest is missing: put it after --")
    try:
        process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    except OSError as error:
        print(f"windows-tern-check: cannot run {command[0]}: {error}")
        return 1
    try:
        data, _ = process.communicate(timeout=args.timeout)
        status: int | None = process.returncode
    except subprocess.TimeoutExpired:
        process.kill()
        data, _ = process.communicate()
        status = None
    text = data.decode("utf-8", "replace")
    summary, failed = judge(parse(text), status)
    print("windows-tern-check: what Tern and the program did")
    for line in summary:
        print(f"  {line}")
    if failed:
        print("windows-tern-check: FAILED")
        for line in failed:
            print(f"  failed: {line}")
        print("output of the guest's script:")
        print(text)
        return 1
    print("windows-tern-check: passed")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
