#!/usr/bin/env python3
"""Test scripts/windows-tern-check.py against output made up in the form
scripts/windows-tern-check.ps1 prints: a run that passed, as the guest printed it with Tern
0.9.50, and one with each condition broken: a step that failed, the `hello` reply as an APC
string where a ConPTY drops it, a recording with no frame that drew the counter at 1, a
console whose input mode changed, a program that exited 1, and a command that ended 1.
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


def output(
    steps: dict[str, bool] | None = None,
    probe: str = OSC_REPLY,
    record: list[str] = RECORD,
    after_modes: str = MODES,
    exit: str = "0",
) -> str:
    """What the guest's script prints, with each part replaceable."""

    def section(name: str, *lines: str) -> str:
        return "\r\n".join([f"TERN-CHECK-BEGIN;{name};", *lines, f"TERN-CHECK-END;{name};"])

    oks = {name: True for name in check.STEPS} | (steps or {})

    def step(name: str) -> str:
        return f"TERN-CHECK-STEP;{name};ok={str(oks[name]).lower()};ms=10;"

    return "\r\n".join(
        [
            section("tern", "tern 0.9.50 (7d93588)"),
            step("serve"),
            section("serve-out", '{"control":{"host":"127.0.0.1","port":49928}}'),
            step("ready"),
            step("hello-probe"),
            section("hello-probe", probe),
            step("surface"),
            section("tree-before", tree("count: 0")),
            step("key"),
            section("tree-after", tree("count: 1")),
            step("quit"),
            section(
                "report",
                f"TERN-CONSOLE-BEFORE;{MODES}",
                f"TERN-CONSOLE-AFTER;{after_modes}exit={exit};ms=1596;",
            ),
            section("record", *record),
            section("left-running"),
            "",
        ]
    )


class JudgeTests(unittest.TestCase):
    def judged(self, text: str, status: int | None = 0) -> list[str]:
        return check.judge(check.parse(text), status)[1]

    def test_a_run_like_the_guests_passes(self) -> None:
        summary, failed = check.judge(check.parse(output()), 0)
        self.assertEqual(failed, [])
        self.assertIn("hello probe: DA1 answered after it: \\x1b[?62;52;c", summary)

    def test_a_failed_step_fails(self) -> None:
        self.assertIn("the step key failed", self.judged(output(steps={"key": False})))

    def test_an_apc_reply_fails(self) -> None:
        failed = self.judged(output(probe=APC_REPLY))
        self.assertIn("the hello probe read no hello reply as OSC 877", failed)
        self.assertIn("the hello probe read an APC string, which a ConPTY's input parser drops", failed)

    def test_a_recording_without_the_keys_frame_fails(self) -> None:
        record = [line for line in RECORD if '"verb":"f"' not in line]
        self.assertIn("the program's recording holds no frame that drew count: 1", self.judged(output(record=record)))

    def test_a_changed_input_mode_fails(self) -> None:
        changed = MODES.replace("in=0x000001e7", "in=0x000002e7", 1)
        failed = self.judged(output(after_modes=changed))
        self.assertEqual(len([line for line in failed if line.startswith("the console's input mode")]), 1, failed)

    def test_a_program_that_exits_1_fails(self) -> None:
        self.assertIn("the program exited 1, not 0", self.judged(output(exit="1")))

    def test_a_command_that_ends_1_fails(self) -> None:
        self.assertIn("the command ended with status 1, not 0", self.judged(output(), status=1))


if __name__ == "__main__":
    unittest.main()
