#!/usr/bin/env python3
"""Check the pure functions of scripts/vm.py: the names a guest and a snapshot may have, the
parse of `utmctl list`, the lease pick, what the Automation helper's exit status and a timed
out step say, and the pins of scripts/config/windows-vm.json.

Nothing here starts UTM, runs `utmctl` or touches a guest; `mise run test-scripts` runs it.
"""

from __future__ import annotations

import json
import unittest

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
        self.assertEqual(vm.parse_pid('"pid"=4242\n'), 4242)
        self.assertEqual(vm.parse_pid('"pid" = 7'), 7)
        self.assertIsNone(vm.parse_pid('"pid"=[ NULL ]'))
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
