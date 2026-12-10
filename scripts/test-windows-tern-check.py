#!/usr/bin/env python3
"""Test scripts/windows-tern-check.py against output made up in the form
scripts/windows-tern-check.ps1 prints: a run that passed, as the guest printed it with Tern
0.9.50, and, a row of the table in `JudgeTests` each, one with each condition broken.
`mise run test-scripts` runs it.
"""

from __future__ import annotations

import importlib.util
import json
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location("windows_tern_check", HERE / "windows-tern-check.py")
assert _spec and _spec.loader
check = importlib.util.module_from_spec(_spec)
sys.path.insert(0, str(HERE))
_spec.loader.exec_module(check)

OSC_ERROR = '\\x1b]877;tsp;r;{"r":"err","code":"bad"}\\x1b\\\\\\x1b[?62;52;c'
OSC_REPLY = '\\x1b]877;tsp;r;{"r":"hello","v":1,"term":"tern","ver":"0.9.50"}\\x1b\\\\\\x1b[?62;52;c'
APC_REPLY = '\\x1b_tsp;r;{"r":"hello","v":1}\\x1b\\\\\\x1b[?62;52;c'
MODES = "in=0x000001e7;out=0x00000007;cpin=437;cpout=437;sin=0x000001e7;sout=0x00000007;"


def entry(direction: str, verb: str, body: dict[str, object]) -> str:
    return json.dumps({"t": 1, "dir": direction, "verb": verb, "params": {}, "body": body}, separators=(",", ":"))


RECORD = [
    entry("out", "q", {"app": "tty-example", "q": "hello", "v": [1]}),
    entry("in", "r", {"r": "hello", "v": 1, "cols": 159}),
    entry("out", "o", {"id": "s1", "mode": "inline", "title": "Counter"}),
    entry("in", "e", {"ev": "ack", "s": 1, "sf": "s1"}),
    entry("out", "f", {"ops": [["text", "main.count", "replace", "count: 1"]], "s": 2, "sf": "s1"}),
    entry("out", "x", {"id": "s1", "keep": True}),
]


def tree(shown: str) -> str:
    node = {"tag": "div", "class": "sf sf-text", "text": shown, "rect": [16.0, 56.0, 1248.0, 16.5]}
    return json.dumps({"ok": True, "tree": [{"tag": "main", "children": [node]}]}, separators=(",", ":"))


def without(lines: list[str], text: str) -> list[str]:
    return [line for line in lines if text not in line]


def output(
    steps: dict[str, bool | None] | None = None,
    probe: str = OSC_REPLY,
    record: list[str] | None = RECORD,
    before_modes: str = MODES,
    after_modes: str = MODES,
    exit: str = "0",
    after_shown: str = "count: 1",
    before_shown: str = "count: 0",
    report: bool = True,
    left: list[str] | None = [],
    cleanup: str | None = "removed=true;folder=C:\\Temp\\tern-check-0123456789ab",
    cleanup_error: list[str] | None = None,
) -> str:
    """What the guest's script prints, with each part replaceable; `None` leaves a part out."""

    def section(name: str, *lines: str) -> str:
        return "\r\n".join([f"TERN-CHECK-BEGIN;{name};", *lines, f"TERN-CHECK-END;{name};"])

    oks = {name: True for name in check.STEPS} | (steps or {})

    def step(name: str) -> str:
        if oks[name] is None:
            return ""
        return f"TERN-CHECK-STEP;{name};ok={str(oks[name]).lower()};ms=10;"

    return "\r\n".join(
        [
            section("tern", "tern 0.9.50 (7d93588)", "exe=C:\\Users\\someone\\AppData\\Local\\Programs\\Tern\\tern.exe"),
            step("serve"),
            section("serve-out", '{"control":{"host":"127.0.0.1","port":49928}}'),
            step("ready"),
            step("hello-probe"),
            section("hello-probe", probe),
            step("surface"),
            section("tree-before", tree(before_shown)),
            step("key"),
            section("tree-after", tree(after_shown)),
            step("quit"),
            section(
                "report",
                f"TERN-CONSOLE-BEFORE;{before_modes}",
                f"TERN-CONSOLE-AFTER;{after_modes}exit={exit};ms=1596;",
            )
            if report
            else "",
            section("record", *record) if record is not None else "",
            section("left-running", *left) if left is not None else "",
            section("cleanup", cleanup) if cleanup is not None else "",
            section("cleanup-error", *cleanup_error) if cleanup_error is not None else "",
            "",
        ]
    )


# Each condition broken alone: the output's changed part, the status, and a line the judge
# must fail with (a line that starts with it, for the console's own wording).
BROKEN = [
    ("a step that failed", dict(steps={"key": False}), 0, "the step key failed"),
    ("a step that did not run", dict(steps={"quit": None}), 0, "the step quit did not run"),
    ("the hello reply as an APC string", dict(probe=APC_REPLY), 0,
     "the hello probe read an APC string, which a ConPTY's input parser drops"),
    ("the hello reply as an APC string, no OSC", dict(probe=APC_REPLY), 0,
     "the hello probe read no reply to hello as OSC 877"),
    ("an error reply as OSC 877", dict(probe=OSC_ERROR), 0, "the hello probe read no reply to hello as OSC 877"),
    ("no recording", dict(record=None), 0, "the program's recording holds no the hello the program sent (out q)"),
    ("no hello sent", dict(record=without(RECORD, '"verb":"q"')), 0,
     "the program's recording holds no the hello the program sent (out q)"),
    ("no hello reply arrived", dict(record=without(RECORD, '"verb":"r"')), 0,
     "the program's recording holds no the hello reply that arrived (in r)"),
    ("an error reply arrived", dict(record=[line.replace('"r":"hello"', '"r":"err"') for line in RECORD]), 0,
     "the program's recording holds no the hello reply that arrived (in r)"),
    ("no surface opened", dict(record=without(RECORD, '"verb":"o"')), 0,
     "the program's recording holds no the surface the program opened (out o)"),
    ("no close sent", dict(record=without(RECORD, '"verb":"x"')), 0,
     "the program's recording holds no the close the program sent (out x)"),
    ("no frame of the key", dict(record=without(RECORD, '"verb":"f"')), 0,
     "the program's recording holds no frame that drew count: 1"),
    ("a frame that drew count: 12", dict(record=[line.replace("count: 1", "count: 12") for line in RECORD]), 0,
     "the program's recording holds no frame that drew count: 1"),
    ("the counter not shown before the key", dict(before_shown="count: 5"), 0,
     "tern ctl tree never showed the counter at 0"),
    ("the counter unchanged by the key", dict(after_shown="count: 0"), 0,
     "tern ctl tree never showed the counter at 1 after tern ctl key +"),
    ("no report", dict(report=False), 0, "the console check's report does not hold both marked lines"),
    ("a program that exited 1", dict(exit="1"), 0, "the program exited 1, not 0"),
    ("a program that timed out", dict(exit="timeout"), 0, "the program exited timeout, not 0"),
    ("a standard handle not a console's", dict(after_modes=MODES.replace("sin=0x000001e7", "sin=none")), 0,
     "a standard handle the program inherits is not a console's after it ran"),
    ("a changed input mode", dict(after_modes=MODES.replace("in=0x000001e7", "in=0x000002e7", 1)), 0,
     "the console's input mode"),
    ("a changed output mode", dict(after_modes=MODES.replace("out=0x00000007", "out=0x00000003", 1)), 0,
     "the console's output mode"),
    ("a changed output code page", dict(after_modes=MODES.replace("cpout=437", "cpout=65001")), 0,
     "the console's code pages are 437 in, 65001 out after, were 437 in, 437 out before"),
    ("a process left running", dict(left=["4242 tern.exe"]), 0,
     "processes the run started were still running after Tern quit: 4242 tern.exe"),
    ("no word on what was left running", dict(left=None), 0, "the script did not say what was left running"),
    ("the folder not removed", dict(cleanup="removed=false;folder=C:\\Temp\\tern-check-0123456789ab"), 0,
     "the run's folder was not removed"),
    ("no word on the folder", dict(cleanup=None), 0,
     "the script did not say whether the run's folder was removed"),
    ("an error in the cleanup", dict(cleanup_error=["stopping serve: Access is denied."]), 0,
     "the cleanup hit an error: stopping serve: Access is denied."),
    ("a command that ended 1", dict(), 1, "the command ended with status 1, not 0"),
    ("a command ended at its deadline", dict(), None, "the command did not end within its deadline, and was ended"),
]


class JudgeTests(unittest.TestCase):
    def test_a_run_like_the_guests_passes(self) -> None:
        summary, failed = check.judge(check.parse(output()), 0)
        self.assertEqual(failed, [])
        self.assertIn("hello probe: DA1 answered after it: \\x1b[?62;52;c", summary)
        self.assertIn("tern: tern 0.9.50 (7d93588) exe=tern.exe", summary)
        self.assertIn("cleanup: removed=true;folder=tern-check-0123456789ab", summary)

    def test_a_reply_with_an_escaped_quote_passes(self) -> None:
        # A JSON string's `\"`, as the probe writes it: its backslash doubled.
        probe = OSC_REPLY.replace('"ver":"0.9.50"', '"ver":"0.9.50 \\\\"beta\\\\""')
        self.assertEqual(check.judge(check.parse(output(probe=probe)), 0)[1], [])

    def test_each_broken_condition_fails(self) -> None:
        for name, changes, status, line in BROKEN:
            with self.subTest(name):
                failed = check.judge(check.parse(output(**changes)), status)[1]
                self.assertTrue(any(failure.startswith(line) for failure in failed), failed)


if __name__ == "__main__":
    unittest.main()
