#!/usr/bin/env python3
"""Check scripts/vm.py: the names a guest and a snapshot may have, the parse of
`utmctl list`, the lease pick, what the Automation helper's exit status and a timed out
step say, the pins of scripts/config/windows-vm.json, and how a run waits for, launches
and quits UTM.app, against a fake macOS with a clock of its own.

Nothing here starts UTM, runs `utmctl`, sleeps, signals a process or touches a guest;
`mise run test-scripts` runs it.
"""

from __future__ import annotations

import contextlib
import io
import json
import signal
import subprocess
import tempfile
import types
import unittest
from pathlib import Path
from unittest import mock

import vm

UUID = "6F1C2D3E-4A5B-4C6D-8E7F-0123456789AB"
OTHER_UUID = "11111111-2222-3333-4444-555555555555"

LEASES = """{
\tname=swift-tern-sdk
\tip_address=192.168.64.5
\thw_address=1,7a:3:b1:40:2c:e0
\tlease=0x6740a1b2
}
{
\tname=other
\tip_address=192.168.64.9
\thw_address=1,aa:bb:cc:dd:ee:ff
\tlease=0x6740ffff
}
{
\tname=swift-tern-sdk
\tip_address=192.168.64.7
\thw_address=1,7a:3:b1:40:2c:e0
\tlease=0x6740b000
}
"""


def good_pins() -> dict:
    def pin(name: str) -> dict:
        return {"url": f"https://example.org/{name}", "sha256": "ab" * 32}

    return {
        "git": pin("git"),
        "utmGuestTools": pin("tools"),
        "visualStudio": pin("vs"),
        "swift": {"6.3.3": pin("swift")},
    }


class GuestAndSnapshotNames(unittest.TestCase):
    def test_a_guest_of_the_package_is_prefixed_and_a_plain_file_name(self) -> None:
        for name in ("swift-tern-sdk-windows-11", "swift-tern-sdk-a", "swift-tern-sdk-1.2_x"):
            self.assertTrue(vm.valid_guest_name(name), name)

    def test_anything_else_is_not_a_guest_of_the_package(self) -> None:
        for name in (
            "",
            "other-project-windows-11",
            "swift-tern-sdk-",
            "swift-tern-sdk-../x",
            "swift-tern-sdk-a/b",
            "swift-tern-sdk-a b",
            "swift-tern-sdk--x",
            "swift-tern-sdk-x\n",
        ):
            self.assertFalse(vm.valid_guest_name(name), repr(name))

    def test_a_snapshot_name_is_one_folder_name(self) -> None:
        for name in ("provisioned", "a", "2026-12.03_x", "x" * 64):
            self.assertEqual(vm.check_snapshot_name(name), name)

    def test_a_snapshot_name_cannot_leave_the_snapshots_folder(self) -> None:
        for name in ("", ".", "..", "../x", "a/b", ".hidden", "-x", "x" * 65, "a b", "a\n"):
            with self.assertRaises(vm.VMError, msg=repr(name)):
                vm.check_snapshot_name(name)


class UtmList(unittest.TestCase):
    def test_rows_are_read_and_noise_is_dropped(self) -> None:
        text = (
            "UUID                                 Status   Name\n"
            f"{UUID.lower()} started  swift-tern-sdk-windows-11\n"
            f"{OTHER_UUID} stopped  My Other VM  \n"
            "OSStatus error -10004\n"
            "\n"
        )
        self.assertEqual(
            vm.parse_utm_list(text),
            [
                vm.UtmRow(UUID, "started", "swift-tern-sdk-windows-11"),
                vm.UtmRow(OTHER_UUID, "stopped", "My Other VM"),
            ],
        )

    def test_a_row_is_found_by_uuid_in_any_case_and_never_by_name(self) -> None:
        rows = vm.parse_utm_list(f"{UUID} started same\n{OTHER_UUID} stopped same\n")
        self.assertEqual(vm.find_row(rows, UUID.lower()), rows[0])
        self.assertEqual(vm.find_row(rows, OTHER_UUID), rows[1])
        self.assertIsNone(vm.find_row(rows, "same"))

    def test_nothing_listed_is_no_rows(self) -> None:
        self.assertEqual(vm.parse_utm_list(""), [])
        self.assertEqual(vm.parse_utm_list("no virtual machines\n"), [])


class Processes(unittest.TestCase):
    def test_the_pid_is_read_from_lsappinfo(self) -> None:
        self.assertEqual(vm.parse_pid("pid = 4242 token=[sess=1 pid=4242 uid:501]"), 4242)
        self.assertIsNone(vm.parse_pid("pid = [ NULL ]"))
        self.assertIsNone(vm.parse_pid(""))

    def test_only_a_program_that_runs_the_guest_holds_its_disk(self) -> None:
        self.assertTrue(vm.holders_running("p100\ncqemu-system-aarch64\n"))
        self.assertTrue(vm.holders_running("p1\ncmdworker_shared\np2\ncUTM\n"))
        self.assertFalse(vm.holders_running("p1\ncmdworker_shared\np2\ncmds\np3\ncbackupd\n"))
        self.assertFalse(vm.holders_running(""))


class Leases(unittest.TestCase):
    def test_the_latest_lease_of_the_guests_mac_wins(self) -> None:
        self.assertEqual(vm.pick_lease(LEASES, "7a:03:b1:40:2c:e0"), "192.168.64.7")

    def test_octets_without_zero_padding_match_the_padded_address(self) -> None:
        leases = "{\n\tip_address=10.0.0.2\n\thw_address=1,6:a:b:c:d:e\n\tlease=0x10\n}\n"
        self.assertEqual(vm.pick_lease(leases, "06:0A:0b:0c:0d:0E"), "10.0.0.2")

    def test_another_mac_or_none_is_no_address(self) -> None:
        self.assertIsNone(vm.pick_lease(LEASES, "00:00:00:00:00:01"))
        self.assertIsNone(vm.pick_lease("", "7a:03:b1:40:2c:e0"))
        self.assertIsNone(vm.pick_lease(LEASES, "not a mac"))

    def test_an_entry_without_an_address_is_skipped(self) -> None:
        leases = "{\n\thw_address=1,7a:3:b1:40:2c:e0\n\tlease=0x99\n}\n"
        self.assertIsNone(vm.pick_lease(leases, "7a:03:b1:40:2c:e0"))


class Grant(unittest.TestCase):
    APP = "com.example.Terminal"

    def test_a_granted_run_has_nothing_to_say(self) -> None:
        self.assertIsNone(vm.grant_message(vm.GRANT_GRANTED, self.APP))

    def test_an_unanswered_grant_names_the_app_and_the_command_a_person_runs(self) -> None:
        message = vm.grant_message(vm.GRANT_UNANSWERED, self.APP) or ""
        self.assertIn(self.APP, message)
        self.assertIn("mise run vm:windows-grant", message)
        self.assertIn("an agent never runs it", message)

    def test_a_refused_grant_says_where_a_person_switches_it_on(self) -> None:
        message = vm.grant_message(vm.GRANT_REFUSED, self.APP) or ""
        self.assertIn(self.APP, message)
        self.assertIn("Automation", message)
        self.assertIn("an agent never runs it", message)

    def test_every_other_status_is_a_failure_with_its_reason(self) -> None:
        self.assertIn("not running", vm.grant_message(vm.GRANT_NO_APP, self.APP) or "")
        self.assertIn("OSStatus -600", vm.grant_message(vm.GRANT_OTHER, self.APP, "OSStatus -600") or "")
        # `swift` itself exits 1 when it cannot compile the helper.
        message = vm.grant_message(1, self.APP, "error: build failed") or ""
        self.assertIn("exit 1", message)
        self.assertIn("build failed", message)

    def test_the_statuses_are_the_helpers(self) -> None:
        source = (vm.ROOT / "scripts/utm-automation.swift").read_text(encoding="utf-8")
        for name, value in (
            ("granted", vm.GRANT_GRANTED),
            ("refused", vm.GRANT_REFUSED),
            ("unanswered", vm.GRANT_UNANSWERED),
            ("notRunning", vm.GRANT_NO_APP),
            ("failed", vm.GRANT_OTHER),
        ):
            self.assertIn(f"let {name}: Int32 = {value}\n", source)

    def test_a_denial_help_says_how_macos_is_made_to_ask_again(self) -> None:
        text = vm.grant_denied_help(self.APP)
        self.assertIn("tccutil reset AppleEvents", text)
        self.assertIn("mise run vm:windows-grant", text)

    def test_the_responsible_app_is_the_one_macos_names(self) -> None:
        self.assertEqual(vm.responsible_app({"__CFBundleIdentifier": self.APP}), self.APP)
        self.assertIn("terminal", vm.responsible_app({}))

    def test_a_utmctl_denial_or_timeout_gets_what_it_means(self) -> None:
        denied = vm.explain_utmctl_error("OSStatus error -1743", self.APP)
        self.assertIn("mise run vm:windows-grant", denied)
        silent = vm.explain_utmctl_error("OSStatus error -1712", self.APP)
        self.assertIn("an agent does not retry it", silent)
        self.assertEqual(vm.explain_utmctl_error("boom", self.APP), "boom")


class Start(unittest.TestCase):
    NOISE = "OSStatus error -10004\n"

    def test_a_successful_start_has_no_failure(self) -> None:
        self.assertIsNone(vm.start_failure(0, "", "anything"))

    def test_the_noise_hide_adds_is_not_a_failure(self) -> None:
        self.assertIsNone(vm.start_failure(1, "", self.NOISE))

    def test_a_real_failure_is_reported_without_the_noise(self) -> None:
        self.assertEqual(
            vm.start_failure(1, "", f"{self.NOISE}Error: no such virtual machine\n"),
            "Error: no such virtual machine",
        )

    def test_the_noise_is_stripped_line_by_line(self) -> None:
        self.assertEqual(vm.strip_hide_noise(f"a\n{self.NOISE}b"), "a\nb")


class Timeouts(unittest.TestCase):
    def test_a_timeout_names_the_step_and_the_limit(self) -> None:
        self.assertEqual(
            vm.timeout_message("utmctl start", 180), "utmctl start timed out after 3 min"
        )
        self.assertEqual(vm.timeout_message("lsof", 15), "lsof timed out after 15 s")

    def test_a_hint_follows_the_limit(self) -> None:
        self.assertEqual(
            vm.timeout_message("ssh probe", 30, "the guest may still be booting"),
            "ssh probe timed out after 30 s; the guest may still be booting",
        )

    def test_a_step_is_labelled_without_its_arguments(self) -> None:
        self.assertEqual(vm.command_label(["/usr/bin/ssh", "-i", "key", "host"]), "ssh")
        self.assertEqual(vm.command_label(["utmctl", "start", "--hide", UUID]), "utmctl start")
        self.assertEqual(vm.command_label(["ssh", "host", "echo secret"]), "ssh")
        self.assertEqual(vm.failed_message(["utmctl", "stop", UUID], 3), "utmctl stop failed (exit 3)")
        self.assertEqual(vm.failed_message(["utmctl", "stop"], 0), "utmctl stop failed (exit 1)")

    def test_a_test_run_has_ci_s_deadline_unless_told_otherwise(self) -> None:
        self.assertEqual(vm.test_timeout_seconds(None), 30 * 60)
        self.assertEqual(vm.test_timeout_seconds("45"), 45 * 60)
        self.assertEqual(vm.test_timeout_seconds("0.5"), 30)

    def test_a_deadline_must_be_a_positive_number_of_minutes(self) -> None:
        for value in ("0", "-3", "soon", "nan", "inf", ""):
            with self.assertRaises(vm.VMError, msg=value):
                vm.test_timeout_seconds(value)


PID = 4242
OWNERS_PID = 5555

# What `lsappinfo info com.utmapp.UTM` printed on this Mac for a running UTM.app: the
# ASN, the pid's session and the times are replaced, and two timing lines (the check-in and its
# duration), which the parser never reads, left out.
REAL_RECORD = """\
"UTM" ASN:0x0-0x123456: 
    bundleID="com.utmapp.UTM"
    bundle path="/Applications/UTM.app"
    executable path="/Applications/UTM.app/Contents/MacOS/UTM"
    pid = 4242 token=[sess=100021 pid=4242 uid:501,501,501 g:20,20 pV:12585906] type="Foreground" flavor=2 Version="132" fileType="APPL" Arch=ARM64 sandboxed 
    coalition: 233308
    launch time =  2026/01/01 10:00:00 ( 3 seconds ago )

"""


def record_of(pid: int, *, hidden: bool = False) -> str:
    text = REAL_RECORD.replace("4242", str(pid))
    return text.replace("0x123456: ", "0x123456: (hidden)", 1) if hidden else text


class UtmRecord(unittest.TestCase):
    def read(self, text: str):
        with mock.patch.object(vm, "output", lambda *args, **kwargs: text):
            return vm.utm_record()

    def test_the_real_record_has_a_pid_and_no_state_when_visible(self) -> None:
        self.assertEqual(vm.parse_pid(REAL_RECORD), PID)
        self.assertEqual(self.read(REAL_RECORD), (PID, False))

    def test_a_hidden_header_is_a_hidden_app(self) -> None:
        self.assertEqual(self.read(record_of(PID, hidden=True)), (PID, True))

    def test_no_record_or_no_name_or_no_pid_is_not_running_yet(self) -> None:
        self.assertIsNone(self.read(""))
        self.assertIsNone(self.read("\n"))
        self.assertIsNone(self.read(REAL_RECORD.replace('"UTM" ', "")))
        self.assertIsNone(self.read(REAL_RECORD.replace("4242", "[ NULL ]")))
        self.assertIsNone(self.read("[ NULL ]"))


class FakeMac:
    """A macOS whose UTM.app is, at each time on a clock only `sleep` moves, the process
    `timeline` gives as `(from second, pid or None)`. A SIGTERM to a process ends it unless
    `stuck`; an Apple Event quit ends it too."""

    def __init__(
        self,
        timeline: list[tuple[float, int | None]],
        *,
        stuck: bool = False,
        interrupt_at: float | None = None,
    ) -> None:
        self.timeline = timeline
        self.stuck = stuck
        self.interrupt_at = interrupt_at
        self.now = 0.0
        self.dead: set[int] = set()
        self.kills: list[tuple[int, int]] = []
        self.opens: list[list[str]] = []
        self.quits: list[list[str]] = []
        self.stdout = io.StringIO()

    def pid(self) -> int | None:
        current = None
        for at, pid in self.timeline:
            if self.now >= at:
                current = pid
        return None if current in self.dead else current

    def output(self, args: list[str], *, timeout: float | None = None) -> str:
        assert args == ["lsappinfo", "info", "com.utmapp.UTM"], args
        pid = self.pid()
        return "" if pid is None else record_of(pid)

    def run(self, args: list[str], **kwargs):
        if args[:2] == ["open", "-g"]:
            self.opens.append(args)
        elif args[0] == "osascript":
            self.quits.append(args)
            if (pid := self.pid()) is not None:
                self.dead.add(pid)
        else:
            raise AssertionError(f"unexpected command {args}")
        return subprocess.CompletedProcess(args, 0, "", "")

    def monotonic(self) -> float:
        return self.now

    def sleep(self, seconds: float) -> None:
        self.now += seconds
        if self.interrupt_at is not None and self.now >= self.interrupt_at:
            self.interrupt_at = None  # once: the cleanup that follows is not interrupted
            raise KeyboardInterrupt

    def kill(self, pid: int, number: int) -> None:
        self.kills.append((pid, number))
        if not self.stuck:
            self.dead.add(pid)


class Launch(unittest.TestCase):
    @contextlib.contextmanager
    def run_with(
        self,
        timeline: list[tuple[float, int | None]],
        *,
        grant: int = vm.GRANT_UNANSWERED,
        guests: list[str] | None = None,
        **kwargs,
    ):
        mac = FakeMac(timeline, **kwargs)
        with contextlib.ExitStack() as stack:
            stack.enter_context(mock.patch.object(vm, "output", mac.output))
            stack.enter_context(mock.patch.object(vm, "run", mac.run))
            stack.enter_context(
                mock.patch.object(
                    vm, "time", types.SimpleNamespace(monotonic=mac.monotonic, sleep=mac.sleep)
                )
            )
            stack.enter_context(mock.patch.object(vm.os, "kill", mac.kill))
            stack.enter_context(mock.patch.object(vm, "UTM_RUN", vm.UtmRun()))
            stack.enter_context(
                mock.patch.object(vm, "utm_running_guests", lambda: list(guests or []))
            )
            stack.enter_context(
                mock.patch.object(vm, "automation_check", lambda **_: (grant, ""))
            )
            stack.enter_context(mock.patch.object(vm, "responsible_app", lambda _: "Terminal"))
            stack.enter_context(contextlib.redirect_stdout(mac.stdout))
            yield mac

    def test_a_launch_waits_for_the_record_and_remembers_the_process(self) -> None:
        with self.run_with([(0, None), (2, PID)]) as mac:
            vm.utm_launch()
            self.assertEqual(len(mac.opens), 1)
            self.assertEqual(vm.UTM_RUN.launched_pid, PID)
            self.assertEqual(mac.now, 2.0)
            self.assertEqual(mac.stdout.getvalue(), "vm: launched UTM.app in the background\n")

    def test_a_launch_that_never_shows_fails_with_nothing_to_quit(self) -> None:
        with self.run_with([(0, None)]) as mac:
            with self.assertRaises(vm.VMError) as raised:
                vm.utm_launch()
            self.assertGreater(mac.now, vm.UTM_LAUNCH_TIMEOUT)
            self.assertEqual(vm.utm_release(), "")
            self.assertEqual((mac.kills, mac.quits), ([], []))
        self.assertEqual(
            str(raised.exception),
            "the launch of UTM.app timed out after 30 s; "
            "if UTM.app opens anyway, quit it by hand; this run does not",
        )

    def test_a_launch_that_succeeded_and_is_still_ours_is_quit_once_by_sigterm(self) -> None:
        with self.run_with([(0, None), (1, PID)]) as mac:
            vm.utm_launch()
            note = vm.utm_release()
            self.assertEqual(mac.kills, [(PID, signal.SIGTERM)])
            self.assertEqual(mac.quits, [])
            self.assertEqual(vm.utm_release(), "")  # nothing is left to quit
            self.assertEqual(mac.kills, [(PID, signal.SIGTERM)])
        self.assertEqual(note, "UTM.app, which this run launched, was quit")

    def test_a_granted_run_quits_the_launch_by_apple_event_not_by_signal(self) -> None:
        with self.run_with([(0, None), (1, PID)]) as mac:
            vm.utm_launch()
            vm.UTM_RUN.authorized = True
            self.assertIn("was quit", vm.utm_release())
            self.assertEqual(len(mac.quits), 1)
            self.assertEqual(mac.kills, [])

    def test_a_launch_that_cannot_be_quit_says_what_is_left_running(self) -> None:
        with self.run_with([(0, None), (1, PID)], stuck=True) as mac:
            vm.utm_launch()
            note = vm.utm_release()
            self.assertEqual(mac.kills, [(PID, signal.SIGTERM)])
        self.assertIn(f"UTM.app (process {PID})", note)
        self.assertIn("is still running with no guest in it", note)
        self.assertIn("did not quit within 30 s", note)

    def test_a_guest_running_keeps_the_launched_app_open(self) -> None:
        with self.run_with([(0, None), (1, PID)], guests=["sandbox"]) as mac:
            vm.utm_launch()
            note = vm.utm_release()
            self.assertEqual((mac.kills, mac.quits), ([], []))
            self.assertEqual(vm.utm_pid(), PID)
        self.assertEqual(note, "UTM.app, which this run launched, stays open: sandbox is running")

    def test_the_launch_dying_and_the_owners_app_appearing_signals_nothing(self) -> None:
        # The run's UTM.app dies; later the owner opens their own, which is another process.
        timeline = [(0, None), (1, PID), (5, None), (8, OWNERS_PID)]
        with self.run_with(timeline) as mac:
            vm.utm_launch()
            vm.UTM_RUN.authorized = True  # even with the grant held: it is not ours to quit
            mac.now = 10
            note = vm.utm_release()
            self.assertEqual((mac.kills, mac.quits), ([], []))
            self.assertEqual(vm.utm_pid(), OWNERS_PID)
        self.assertEqual(
            note,
            f"the UTM.app now running (process {OWNERS_PID}) is not the one this run "
            f"launched (process {PID}); it was left open",
        )

    def test_a_launch_that_died_and_left_nothing_says_nothing(self) -> None:
        with self.run_with([(0, None), (1, PID), (5, None)]) as mac:
            vm.utm_launch()
            mac.now = 6
            self.assertEqual(vm.utm_release(), "")
            self.assertEqual((mac.kills, mac.quits), ([], []))

    def test_an_app_this_run_did_not_launch_is_never_signalled_without_the_grant(self) -> None:
        with self.run_with([(0, OWNERS_PID)]) as mac:
            with self.assertRaises(vm.VMError) as raised:
                vm.utm_quit()
            self.assertEqual((mac.kills, mac.quits), ([], []))
            self.assertEqual(vm.utm_release(), "")
            self.assertEqual(vm.utm_pid(), OWNERS_PID)
        self.assertIn("this run may not quit it", str(raised.exception))

    def test_an_app_this_run_did_not_launch_is_quit_by_apple_event_with_the_grant(self) -> None:
        with self.run_with([(0, OWNERS_PID)], grant=vm.GRANT_GRANTED) as mac:
            self.assertTrue(vm.utm_quit())
            self.assertEqual(len(mac.quits), 1)
            self.assertEqual(mac.kills, [])

    def test_stopping_with_quit_says_so_only_when_it_quit_something(self) -> None:
        with self.run_with([(0, None)]) as mac:
            vm.utm_quit_when_alone("sandbox")
            self.assertFalse(vm.utm_quit())
            self.assertEqual(mac.stdout.getvalue(), "")
        with self.run_with([(0, OWNERS_PID)], grant=vm.GRANT_GRANTED) as mac:
            vm.utm_quit_when_alone("sandbox")
            self.assertEqual(mac.stdout.getvalue(), "vm: UTM.app quit\n")
        with self.run_with([(0, OWNERS_PID)], guests=["other"]) as mac:
            vm.utm_quit_when_alone("sandbox")
            self.assertEqual(mac.stdout.getvalue(), "vm: UTM.app stays open: other is running\n")
            self.assertEqual((mac.kills, mac.quits), ([], []))

    def test_a_launch_interrupted_after_it_showed_is_quit(self) -> None:
        with self.run_with([(0, None), (1, PID)], interrupt_at=1.5) as mac:
            vm.utm_launch()
            with self.assertRaises(KeyboardInterrupt):
                mac.sleep(1)
            self.assertIn("was quit", vm.utm_release())
            self.assertEqual(mac.kills, [(PID, signal.SIGTERM)])

    def test_a_run_that_launched_the_app_and_is_refused_quits_it(self) -> None:
        with self.run_with([(0, None), (1, PID)]) as mac:
            with self.assertRaises(vm.VMError) as raised:
                vm.utm_ensure()
            self.assertEqual(mac.kills, [(PID, signal.SIGTERM)])
        self.assertIn("no Automation grant", str(raised.exception))
        self.assertTrue(str(raised.exception).endswith("UTM.app, which this run launched, was quit"))

    def test_a_running_app_is_neither_launched_nor_waited_for(self) -> None:
        with self.run_with([(0, OWNERS_PID)]) as mac:
            with self.assertRaises(vm.VMError):  # no grant: stops before `utmctl`
                vm.utm_ensure()
            self.assertEqual((mac.opens, mac.now, mac.kills), ([], 0.0, []))
            self.assertIsNone(vm.UTM_RUN.launched_pid)


class FakeGuest:
    """A guest that is booting, with a clock only `sleep` moves: its DHCP lease appears at
    `lease_at` and port 22 opens at `port_at` (never when `None`); sshd then resets every
    connection until `keys_at` and takes the keys from then on (never when `None`, and it
    refuses them all)."""

    DENIED = "swift@host: Permission denied (publickey,password,keyboard-interactive)."
    RESET = "kex_exchange_identification: read: Connection reset by peer"
    CLOSED = "nc: connectx to 192.168.64.7 port 22 (tcp) failed: Connection refused"

    def __init__(
        self,
        *,
        lease_at: float | None = 60,
        port_at: float | None = None,
        keys_at: float | None = None,
    ) -> None:
        self.lease_at = lease_at
        self.port_at = port_at
        self.keys_at = keys_at
        self.now = 0.0
        self.stdout = io.StringIO()

    def port_opened(self) -> bool:
        return self.port_at is not None and self.now >= self.port_at

    def ssh_probe(self, name: str) -> tuple[bool, str]:
        if not self.port_opened():
            return False, self.CLOSED
        if self.keys_at is None:
            return False, self.DENIED
        if self.now >= self.keys_at:
            return True, ""
        return False, self.RESET

    def windows_ip(self, name: str) -> str:
        if self.lease_at is None or self.now < self.lease_at:
            raise vm.VMError(f"no address for {name}")
        return "192.168.64.7"

    def port_open(self, host: str, port: int) -> bool:
        return port == 22 and self.port_opened()

    def monotonic(self) -> float:
        return self.now

    def sleep(self, seconds: float) -> None:
        self.now += seconds


class Provision(unittest.TestCase):
    NAME = "swift-tern-sdk-windows-11"

    @contextlib.contextmanager
    def booting(self, **timeline):
        guest = FakeGuest(**timeline)
        with contextlib.ExitStack() as stack:
            for target, value in {
                "ssh_probe": guest.ssh_probe,
                "windows_ip": guest.windows_ip,
                "port_open": guest.port_open,
                "time": types.SimpleNamespace(
                    monotonic=guest.monotonic, sleep=guest.sleep
                ),
                "floor_swift_version": lambda: "6.3.3",
                "load_pins": lambda: {},
                "pin_problems": lambda pins, version: [],
                "write_ssh_config": lambda keys=None: None,
                "run": lambda args, **kwargs: subprocess.CompletedProcess(args, 0),
                "windows_run": lambda *args, **kwargs: types.SimpleNamespace(returncode=0),
            }.items():
                stack.enter_context(mock.patch.object(vm, target, value))
            stack.enter_context(contextlib.redirect_stdout(guest.stdout))
            yield guest

    def test_a_port_that_opens_after_180_s_and_takes_the_key_goes_on_with_it(self) -> None:
        with self.booting(port_at=200, keys_at=200) as guest:
            vm.windows_provision(self.NAME, [])
            self.assertGreaterEqual(guest.now, 200)
            output = guest.stdout.getvalue()
        self.assertNotIn("password", output)
        self.assertIn("provisioning swift-tern-sdk-windows-11 (pass 1)", output)

    def test_sshd_that_is_still_starting_when_the_port_opens_is_given_time(self) -> None:
        with self.booting(port_at=100, keys_at=130) as guest:
            vm.windows_provision(self.NAME, [])
            output = guest.stdout.getvalue()
        self.assertNotIn("password", output)
        self.assertIn("(pass 1)", output)

    def test_a_port_that_opens_and_refuses_every_key_takes_the_password_path(self) -> None:
        with self.booting(port_at=100) as guest:
            vm.windows_provision(self.NAME, [])
            output = guest.stdout.getvalue()
        self.assertIn("asks for a password until its key is installed", output)
        self.assertIn("(pass 1)", output)

    def test_a_guest_that_takes_the_key_at_once_waits_for_nothing(self) -> None:
        with self.booting(port_at=0, keys_at=0) as guest:
            self.assertTrue(vm.first_contact(self.NAME))
            self.assertEqual(guest.now, 0)

    def test_a_sshd_that_never_settles_fails_naming_what_it_said(self) -> None:
        with self.booting(port_at=100, keys_at=10**9) as guest:
            with self.assertRaises(vm.VMError) as raised:
                vm.first_contact(self.NAME)
        self.assertIn(
            "the first SSH login to swift-tern-sdk-windows-11 timed out after 60 s; "
            + FakeGuest.RESET,
            str(raised.exception),
        )

    def test_a_port_that_never_opens_says_what_was_seen_and_asserts_no_cause(self) -> None:
        with self.booting(lease_at=60) as guest:
            with self.assertRaises(vm.VMError) as raised:
                vm.windows_provision(self.NAME, [])
            self.assertGreater(guest.now, vm.BOOT_TIMEOUT)
        message = str(raised.exception)
        self.assertIn("got the address 192.168.64.7", message)
        self.assertIn("nothing listened on port 22 for 10 min", message)
        self.assertIn("may still be booting", message)
        self.assertIn("run `mise run vm:windows-provision` again", message)
        self.assertIn("Add-WindowsCapability", message)
        self.assertNotIn("has no SSH server yet", message)

    def test_a_guest_with_no_lease_says_it_got_no_address(self) -> None:
        with self.booting(lease_at=None):
            with self.assertRaises(vm.VMError) as raised:
                vm.first_contact(self.NAME)
        self.assertIn("got no address", str(raised.exception))
        self.assertIn("nothing listened on port 22 for 10 min", str(raised.exception))


class WrongHostKey(unittest.TestCase):
    NAME = "swift-tern-sdk-windows-11"
    FAILED = "Host key verification failed."

    def refuse(self) -> contextlib.AbstractContextManager:
        stack = contextlib.ExitStack()
        probe = mock.Mock(return_value=(False, self.FAILED))
        stack.enter_context(mock.patch.object(vm, "ssh_probe", probe))
        stack.enter_context(mock.patch.object(vm, "wait_for_port", side_effect=AssertionError("waited")))
        stack.enter_context(mock.patch.object(vm.time, "sleep", side_effect=AssertionError("slept")))
        return stack

    def assert_names_the_record(self, raised: vm.VMError) -> None:
        message = str(raised)
        self.assertIn("host key recorded for swift-tern-sdk-windows-11", message)
        self.assertIn(str(vm.KNOWN_HOSTS), message)
        self.assertIn(f"ssh-keygen -R {self.NAME} -f {vm.KNOWN_HOSTS}", message)
        self.assertNotIn("password", message)
        self.assertNotIn("no SSH server", message)

    def test_first_contact_stops_at_once_and_names_the_command(self) -> None:
        with self.refuse(), self.assertRaises(vm.VMError) as raised:
            vm.first_contact(self.NAME)
        self.assert_names_the_record(raised.exception)

    def test_a_key_that_changes_after_the_port_opened_stops_the_run_too(self) -> None:
        answers = [(False, FakeGuest.RESET), (False, self.FAILED)]
        with (
            mock.patch.object(vm, "ssh_probe", side_effect=answers),
            mock.patch.object(vm, "wait_for_port", return_value=True),
            mock.patch.object(vm.time, "sleep", side_effect=AssertionError("slept")),
            self.assertRaises(vm.VMError) as raised,
        ):
            vm.first_contact(self.NAME)
        self.assert_names_the_record(raised.exception)

    def test_waiting_for_ssh_stops_at_once(self) -> None:
        with self.refuse(), self.assertRaises(vm.VMError) as raised:
            vm.wait_for_ssh(self.NAME)
        self.assert_names_the_record(raised.exception)

    def test_stopping_a_guest_does_not_take_it_for_a_guest_without_ssh(self) -> None:
        with (
            self.refuse(),
            mock.patch.object(vm, "guest_running", return_value=True),
            mock.patch.object(vm, "write_ssh_config"),
            mock.patch.object(vm, "utmctl", side_effect=AssertionError("asked UTM")),
            self.assertRaises(vm.VMError) as raised,
        ):
            vm.windows_stop(self.NAME)
        self.assert_names_the_record(raised.exception)


class Proxy(unittest.TestCase):
    """The ProxyCommand's script, run under /bin/sh with a fake `nc` that leaves a mark."""

    def run_script(self, resolve: str) -> tuple[int, list[str]]:
        with tempfile.TemporaryDirectory() as scratch:
            nc = Path(scratch, "nc")
            nc.write_text(f'#!/bin/sh\necho "$@" >> {scratch}/marks\n')
            nc.chmod(0o755)
            result = subprocess.run(["/bin/sh", "-c", vm.proxy_script(resolve, str(nc))])
            marks = Path(scratch, "marks")
            return result.returncode, marks.read_text().splitlines() if marks.exists() else []

    def test_nc_connects_to_the_address_and_port_22(self) -> None:
        status, marks = self.run_script("echo 192.168.64.7")
        self.assertEqual((status, marks), (0, ["192.168.64.7 22"]))

    def test_a_resolver_that_fails_never_runs_nc(self) -> None:
        status, marks = self.run_script("exit 1")
        self.assertNotEqual(status, 0)
        self.assertEqual(marks, [])

    def test_a_resolver_that_prints_nothing_never_runs_nc(self) -> None:
        status, marks = self.run_script("true")
        self.assertNotEqual(status, 0)
        self.assertEqual(marks, [])


class PortProbe(unittest.TestCase):
    def probe(self, returncode: int):
        completed = subprocess.CompletedProcess([], returncode, "", "")
        with mock.patch.object(vm, "run", return_value=completed) as run:
            return vm.port_open("192.168.64.7", 22), run

    def test_an_open_port_is_asked_of_nc_not_of_a_python_socket(self) -> None:
        opened, run = self.probe(0)
        self.assertTrue(opened)
        args = run.call_args.args[0]
        self.assertEqual(args, ["/usr/bin/nc", "-z", "-G", "3", "192.168.64.7", "22"])
        self.assertFalse(run.call_args.kwargs["check"])
        self.assertIsNotNone(run.call_args.kwargs["timeout"])

    def test_a_refused_connection_is_a_closed_port(self) -> None:
        self.assertFalse(self.probe(1)[0])

    def test_a_reboot_waits_until_the_port_has_closed_and_then_for_ssh(self) -> None:
        states = iter([True, True, False])
        calls = []
        with (
            mock.patch.object(vm, "run", return_value=subprocess.CompletedProcess([], 0)),
            mock.patch.object(vm, "ssh_args", return_value=["ssh"]),
            mock.patch.object(vm, "windows_ip", return_value="192.168.64.7"),
            mock.patch.object(vm, "port_open", side_effect=lambda *a: next(states)),
            mock.patch.object(vm, "wait_for_ssh", side_effect=lambda name: calls.append(name)),
            mock.patch.object(vm.time, "sleep"),
        ):
            vm.windows_reboot("swift-tern-sdk-windows-11")
        self.assertEqual(calls, ["swift-tern-sdk-windows-11"])
        self.assertEqual(list(states), [])


class FailedStop(unittest.TestCase):
    NAME = "swift-tern-sdk-windows-11"

    def fail(self, running) -> tuple[str, mock.Mock]:
        stderr = io.StringIO()
        stop = mock.Mock(side_effect=vm.VMError("waiting for the guest to stop timed out after 3 min"))
        with (
            mock.patch.object(vm, "guest_running", side_effect=running),
            mock.patch.object(vm, "windows_start"),
            mock.patch.object(vm, "windows_stop", stop),
            contextlib.redirect_stderr(stderr),
            self.assertRaises(vm.VMError),
            vm.guest_session(self.NAME, keep=False, wait_ssh=False),
        ):
            raise vm.VMError("the run failed")
        return stderr.getvalue(), stop

    def test_a_guest_that_could_not_be_stopped_says_how_to_stop_it(self) -> None:
        text, stop = self.fail([False, True])
        stop.assert_called_once_with(self.NAME)  # asked to shut down, never forced
        self.assertIn(f"could not stop {self.NAME}: waiting for the guest to stop", text)
        self.assertIn(f"{self.NAME} is still running", text)
        self.assertIn("`mise run vm:windows-stop` asks it to shut down again", text)
        self.assertIn("`mise run vm:windows-stop --force` powers it off", text)
        self.assertIn("damage the disk of a Windows that is still booting", text)

    def test_a_guest_that_stopped_after_all_says_nothing_more(self) -> None:
        text, _ = self.fail([False, False])
        self.assertIn("could not stop", text)
        self.assertNotIn("still running", text)

    def test_a_guest_whose_state_is_unknown_is_called_still_running(self) -> None:
        text, _ = self.fail([False, vm.VMError("lsof failed")])
        self.assertIn("is still running", text)


class Options(unittest.TestCase):
    def test_leading_pairs_are_taken_in_any_order(self) -> None:
        remote = ["--timeout", "10", "--name", "swift-tern-sdk-x", "--filter", "Framing"]
        taken = vm.take_leading_options(remote, ("--name", "--timeout"))
        self.assertEqual(taken, {"--timeout": "10", "--name": "swift-tern-sdk-x"})
        self.assertEqual(remote, ["--filter", "Framing"])

    def test_what_follows_the_first_other_word_is_the_guests(self) -> None:
        remote = ["--filter", "X", "--name", "y"]
        self.assertEqual(vm.take_leading_options(remote, ("--name",)), {})
        self.assertEqual(remote, ["--filter", "X", "--name", "y"])

    def test_a_flag_without_a_value_stays(self) -> None:
        remote = ["--name"]
        self.assertEqual(vm.take_leading_options(remote, ("--name",)), {})
        self.assertEqual(remote, ["--name"])

    def test_a_switch_is_taken_with_no_value_among_the_pairs(self) -> None:
        remote = ["--no-console-check", "--timeout", "10", "--filter", "Framing"]
        taken = vm.take_leading_options(remote, ("--name", "--timeout"), ("--no-console-check",))
        self.assertEqual(taken, {"--no-console-check": "", "--timeout": "10"})
        self.assertEqual(remote, ["--filter", "Framing"])

    def test_a_switch_that_is_not_asked_for_stays(self) -> None:
        remote = ["--no-console-check"]
        self.assertEqual(vm.take_leading_options(remote, ("--name",)), {})
        self.assertEqual(remote, ["--no-console-check"])


class ConsoleCheck(unittest.TestCase):
    NAME = "swift-tern-sdk-windows-11"

    def check(self, args: list[str], *, tests: int = 0, console_check: bool = True):
        """`windows_check` with the guest, the delivery, the tests and the console check
        replaced; the calls made, the status and what it printed."""
        stdout = io.StringIO()
        console = mock.Mock(return_value=0)
        with (
            mock.patch.object(vm, "guest_session"),
            mock.patch.object(vm, "windows_deliver"),
            mock.patch.object(vm, "windows_test", return_value=tests),
            mock.patch.object(vm, "windows_console_check", console),
            contextlib.redirect_stdout(stdout),
        ):
            status = vm.windows_check(self.NAME, args, 60, console_check=console_check)
        return status, console, stdout.getvalue()

    def test_passing_tests_are_followed_by_the_console_check(self) -> None:
        status, console, _ = self.check([])
        self.assertEqual(status, 0)
        console.assert_called_once_with(self.NAME)

    def test_failing_tests_are_not(self) -> None:
        status, console, _ = self.check([], tests=1)
        self.assertEqual(status, 1)
        console.assert_not_called()

    def test_some_of_the_tests_are_not_followed_by_it(self) -> None:
        status, console, text = self.check(["--filter", "Framing"])
        self.assertEqual(status, 0)
        console.assert_not_called()
        self.assertIn("console check skipped: the tests ran with arguments", text)

    def test_the_switch_leaves_it_out(self) -> None:
        status, console, text = self.check([], console_check=False)
        self.assertEqual(status, 0)
        console.assert_not_called()
        self.assertIn("console check skipped: --no-console-check", text)

    def run_console_check(self, *, build: int = 0, process: mock.Mock | None = None):
        stdout = io.StringIO()
        guest = mock.Mock(return_value=subprocess.CompletedProcess([], build))
        popen = mock.Mock(return_value=process or mock.Mock(wait=mock.Mock(return_value=0)))
        with (
            mock.patch.object(vm, "windows_guest", guest),
            mock.patch.object(vm.subprocess, "Popen", popen),
            mock.patch.object(vm, "stop_process") as stop,
            contextlib.redirect_stdout(stdout),
        ):
            try:
                status = vm.windows_console_check(self.NAME)
            except vm.VMError as error:
                status = error
        return status, popen, stop, stdout.getvalue()

    def test_a_failed_build_fails_the_check_without_running_it(self) -> None:
        status, popen, _, text = self.run_console_check(build=3)
        self.assertEqual(status, 3)
        popen.assert_not_called()
        self.assertIn("building tty-example exited 3", text)

    def test_the_check_runs_the_script_over_ssh_with_a_terminal_and_returns_its_status(self) -> None:
        status, popen, _, text = self.run_console_check(
            process=mock.Mock(wait=mock.Mock(return_value=1))
        )
        self.assertEqual(status, 1)
        command = popen.call_args.args[0]
        self.assertEqual(command[2], "--timeout")
        self.assertIn("-tt", command[command.index("--") :])
        self.assertEqual(command[-1], "swift-tern-sdk/scripts/windows-console-check.ps1")
        self.assertIn("console check in swift-tern-sdk-windows-11 failed (exit 1)", text)

    def test_a_check_that_outruns_its_limit_is_ended_and_named(self) -> None:
        process = mock.Mock(wait=mock.Mock(side_effect=subprocess.TimeoutExpired("x", 300)))
        status, _, stop, _ = self.run_console_check(process=process)
        stop.assert_called_once_with(process)
        self.assertIsInstance(status, vm.VMError)
        self.assertIn("the console check in swift-tern-sdk-windows-11 timed out after 5 min", str(status))


class Pins(unittest.TestCase):
    def test_complete_pins_have_no_problem(self) -> None:
        self.assertEqual(vm.pin_problems(good_pins(), "6.3.3"), [])

    def test_a_missing_or_malformed_pin_is_named(self) -> None:
        pins = good_pins()
        del pins["git"]
        pins["visualStudio"]["sha256"] = "AB" * 32
        pins["utmGuestTools"]["url"] = "http://example.org/tools"
        problems = vm.pin_problems(pins, "6.3.3")
        self.assertEqual(
            problems,
            [
                "git has no pin",
                "utmGuestTools has no https url",
                "visualStudio has no sha256 (64 lowercase hex digits)",
            ],
        )

    def test_a_swift_version_without_a_pin_is_named(self) -> None:
        self.assertEqual(vm.pin_problems(good_pins(), "6.4"), ["swift 6.4 has no pin"])

    def test_the_committed_pins_are_complete_and_pin_the_checkouts_swift(self) -> None:
        pins = json.loads(vm.WINDOWS_CONFIG.read_text(encoding="utf-8"))
        version = (vm.ROOT / ".swift-version").read_text(encoding="utf-8").strip()
        self.assertEqual(vm.pin_problems(pins, version), [])


if __name__ == "__main__":
    unittest.main()
