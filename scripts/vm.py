#!/usr/bin/env python3
"""The package's VMs: the Linux guest under Lima and the Windows guest under UTM.

docs/guides/vms.md and docs/guides/windows-vm.md are the guides. Disks live under
~/.local/share/vms/<manager>/: LIMA_HOME overrides that, and it is set for this process and
its children only, so other Lima users on the host keep their own default. The Linux guest
mounts the checkout this script runs from and builds into a folder of its own, never the
checkout's `.build`. The Windows guest is a UTM bundle in UTM's own container, addressed
by the UUID in the bundle's config.plist and reached by SSH with a key and a generated
config under ~/.config/swift-tern-sdk/; a push delivers the working tree to a checkout of
its own in the guest. A Windows command holds its guest's lock, bounds every step, and quits
the UTM.app it launched when it ends. Only `mise run vm:windows-grant`, which a person
runs, may make macOS show a prompt.

Commands are `<guest kind>-<action>`; `dispatch` routes on the kind, so another guest kind
adds its own section and its own branch there.
"""

from __future__ import annotations

import argparse
import base64
import contextlib
import dataclasses
import fcntl
import html
import json
import math
import os
import plistlib
import re
import secrets
import shlex
import shutil
import signal
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import uuid
from collections.abc import Callable, Iterator
from pathlib import Path
from typing import NamedTuple

ROOT = Path(__file__).resolve().parent.parent
HOME = Path.home()
VM_ROOT = HOME / ".local/share/vms"

LINUX_CONFIG = ROOT / "scripts/config/lima/swift-tern-sdk-linux.yaml"
LINUX_DEFAULT_NAME = "swift-tern-sdk-linux"

CONFIG_DIR = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config") / "swift-tern-sdk"
SSH_CONFIG = CONFIG_DIR / "vm-ssh.config"
KNOWN_HOSTS = CONFIG_DIR / "vm-known-hosts"
SSH_KEY = CONFIG_DIR / "vm-key"

# UTM. `utmctl` drives UTM.app over Apple Events and launches it, hidden, when it is not
# running; UTM issue 8006 reports `utmctl start` never returning against a UTM.app launched
# that way. This script launches UTM.app itself in the background (`open -g`), checks the
# Automation grant without asking (scripts/utm-automation.swift), and activates UTM.app
# only when `utmctl list` stays unanswered. Everything that only reads (status, ip,
# the guest's state) uses files and the process table, never an Apple Event.
UTM_BUNDLE_ID = "com.utmapp.UTM"
UTM_APP = Path("/Applications/UTM.app")
UTMCTL = shutil.which("utmctl") or str(UTM_APP / "Contents/MacOS/utmctl")
UTM_DOCUMENTS = HOME / "Library/Containers/com.utmapp.UTM/Data/Documents"
UTM_AUTOMATION = ROOT / "scripts/utm-automation.swift"
DHCPD_LEASES = Path("/var/db/dhcpd_leases")

# Every wait is bounded, in seconds; a step that outruns its limit is named in the message.
UTM_TIMEOUT = 180  # a guest to reach a state
UTM_START_TIMEOUT = 180  # `utmctl start`, and the guest's disk opening after it
UTM_CALL_TIMEOUT = 60  # any other `utmctl` command
UTM_LAUNCH_TIMEOUT = 30  # UTM.app appearing after `open -g`: its launch to check-in took 0.1 s
UTM_ANSWER_TIMEOUT = 30  # `utmctl list` answering, in the background and again once activated
UTM_PROBE_TIMEOUT = 10  # one `utmctl list` try within that
UTM_QUIT_TIMEOUT = 30
OPEN_TIMEOUT = 15
LSOF_TIMEOUT = 15  # `lsof` and `lsappinfo`, which only read
GRANT_CHECK_TIMEOUT = 180  # the helper without a prompt: `swift` compiles it first
GRANT_ASK_TIMEOUT = 300  # the helper with the prompt, which waits for a person's click
BOOT_TIMEOUT = 600
SSH_PROBE_TIMEOUT = 30
PORT_PROBE_TIMEOUT = 3  # seconds `nc -z -G` waits to connect
SSH_SETTLE_TIMEOUT = 60  # sshd answering a key after its port opened: it may still be starting
DELIVERY_TIMEOUT = 600
PROVISION_TIMEOUT = 3600  # one pass: the Visual Studio workload alone takes a long while
LOCK_TIMEOUT = 2400  # another command of this guest, a test run at most
CONSOLE_BUILD_TIMEOUT = 600  # `swift build --product tty-example` in the guest
CONSOLE_CHECK_TIMEOUT = 300  # the console check: ssh, PowerShell compiling its probe, the program
TERN_CHECK_TIMEOUT = 1200  # the Tern check: Tern starts in minutes on the guest's CPU renderer
DEFAULT_TEST_MINUTES = 30  # as long as CI gives its Windows job (.github/workflows/ci.yml)

WINDOWS_DEFAULT_NAME = "swift-tern-sdk-windows-11"
WINDOWS_PREFIX = "swift-tern-sdk-"
WINDOWS_USER = "tester"
WINDOWS_CHECKOUT = "swift-tern-sdk"
WINDOWS_TEMP = "C:/Windows/Temp"
WINDOWS_PROVISION_SCRIPT = ROOT / "scripts/provision-windows-vm.ps1"
WINDOWS_CONFIG = ROOT / "scripts/config/windows-vm.json"


class VMError(Exception):
    """A failure the user can act on; printed without a traceback."""


def run(
    args: list[str],
    *,
    check: bool = True,
    capture: bool = False,
    timeout: float | None = None,
    step: str | None = None,
    **kwargs,
):
    """`subprocess.run`, with a missing program or an outrun `timeout` reported as a
    VMError that names `step`; the child is killed when it outruns its limit."""
    try:
        return subprocess.run(
            args,
            check=check,
            capture_output=capture,
            text=capture,
            timeout=timeout,
            **kwargs,
        )
    except FileNotFoundError:
        raise VMError(f"required command is missing: {args[0]}") from None
    except subprocess.TimeoutExpired:
        raise VMError(
            timeout_message(step or command_label(args), timeout or 0)
        ) from None


def output(args: list[str], *, timeout: float | None = None) -> str:
    return run(args, capture=True, timeout=timeout).stdout


def require(*commands: str) -> None:
    for name in commands:
        if shutil.which(name) is None:
            hint = {"limactl": "run `brew install lima`"}.get(name, "install it")
            raise VMError(f"{name} not found: {hint}")


def storage() -> None:
    """Point Lima at the shared VM root for this process and its children."""
    if not os.environ.get("LIMA_HOME"):
        os.environ["LIMA_HOME"] = str(VM_ROOT / "lima")


# Linux (Lima)

# The guests are Lima instances in a LIMA_HOME other tools share, so these commands act only
# on instances this package made: a name with this prefix, created with this parameter.
LINUX_NAME_PREFIX = "swift-tern-sdk-"
LINUX_PACKAGE_PARAM = ("Package", "swift-tern-sdk")


def linux_name() -> str:
    name = os.environ.get("TERN_SDK_LINUX_VM_NAME") or LINUX_DEFAULT_NAME
    if not name.startswith(LINUX_NAME_PREFIX):
        raise VMError(
            f"{name} is not one of this package's guests: its name must start with {LINUX_NAME_PREFIX}"
        )
    return name


def floor_swift_version() -> str:
    return (ROOT / ".swift-version").read_text(encoding="utf-8").strip()


def lima_vm(name: str) -> dict | None:
    # Read the whole list: stopping early used to close the pipe while limactl wrote.
    listing = output(["limactl", "list", "--json"])
    entries = [json.loads(line) for line in listing.splitlines() if line.strip()]
    return next((entry for entry in entries if entry["name"] == name), None)


def owned_vm(name: str) -> dict | None:
    """The VM called `name`, or None; refuse one this package did not make."""
    vm = lima_vm(name)
    key, value = LINUX_PACKAGE_PARAM
    if vm is not None and vm.get("param", {}).get(key) != value:
        raise VMError(f"{name} was not made by this package (no {key}={value}); leaving it alone")
    return vm


def lima_create(name: str) -> None:
    run(
        [
            "limactl",
            "--yes",
            "start",
            f"--name={name}",
            "--mount-only",
            f"{ROOT}:w",
            "--param",
            f"ProjectDir={ROOT}",
            str(LINUX_CONFIG),
        ]
    )


def linux_start(name: str) -> bool:
    """Create or start the VM for this checkout; return whether this call started it."""
    vm = owned_vm(name)
    if vm is None:
        lima_create(name)
        return True
    project_dir = vm.get("param", {}).get("ProjectDir", "")
    running = vm["status"] == "Running"
    if project_dir != str(ROOT):
        if running:
            raise VMError(f"{name} is running for {project_dir}, not {ROOT}")
        # A Lima VM mounts one checkout. Re-point a stopped one at this checkout rather
        # than recreating it, so its toolchains and caches survive a worktree switch.
        run(
            [
                "limactl",
                "edit",
                "--tty=false",
                "--mount-only",
                f"{ROOT}:w",
                "--set",
                f".param.ProjectDir = {json.dumps(str(ROOT))}",
                name,
            ]
        )
    if running:
        return False
    run(["limactl", "start", name])
    return True


def linux_halt(name: str) -> None:
    """Stop the VM whatever state a failed start left it in."""
    vm = lima_vm(name)
    if vm is None or vm["status"] == "Stopped":
        return
    run(["limactl", "stop", *([] if vm["status"] == "Running" else ["--force"]), name])


def linux_stop(name: str) -> None:
    """Stop the VM; one that is stopped or does not exist is reported, not an error."""
    vm = owned_vm(name)
    if vm is None:
        print(f"vm: {name} does not exist")
    elif vm["status"] != "Running":
        print(f"vm: {name} is already stopped ({vm['status']})")
    else:
        run(["limactl", "stop", name])


def linux_delete(name: str) -> None:
    """Delete the VM; one that does not exist is reported, not an error."""
    if owned_vm(name) is None:
        print(f"vm: {name} does not exist")
    else:
        run(["limactl", "delete", name])


# Run for one Swift release: install it when the guest lacks it, print its version, then
# test into a build folder on the guest's own disk, one per checkout and release, never
# the mount's `.build`; the folder's name is the checkout's, with a hash of its whole path
# so two checkouts of one name do not share it. `swiftly install` of a release it holds only
# says so, and it exits 1 after the first install of a release it reports as installed, so
# the status is not read here: a release that is missing fails at `swiftly run`. A marker,
# written once the release's compiler is confirmed, is what spares later runs the install
# and its network; the guest's provision script writes the same one.
LINUX_TEST_SCRIPT = r"""
set -euo pipefail
repo_root="$1"
swift_version="$2"
shift 2
checkout="$(basename "$repo_root")-$(printf %s "$repo_root" | sha256sum | cut -c1-8)"
scratch="$HOME/.cache/swift-tern-sdk/$checkout/swift-$swift_version"
marker="$HOME/.local/state/swift-tern-sdk/swift-$swift_version"

source ~/.local/share/swiftly/env.sh
# Package.swift makes warnings errors only when this is set (mise.toml sets it on the Mac).
export SWIFT_TERN_SDK_WARNINGS_AS_ERRORS=1

if [[ ! -e "$marker" ]]; then
  swiftly install "$swift_version" --assume-yes || true
fi
cd "$repo_root"
# As mise-tasks/test and mise-tasks/test-swift-6.4 do: a run whose compiler is not the
# release's major and minor passes tests it has not earned.
want="$(cut -d. -f1,2 <<<"$swift_version")"
if ! version="$(swiftly run swift --version "+$swift_version" 2>&1)"; then
  echo "$version"
  echo "error: swiftly cannot run Swift ${swift_version}" >&2
  exit 1
fi
echo "$version"
if ! grep -Eq "Swift version ${want//./\\.}\." <<<"$version"; then
  echo "error: this run needs Swift ${want}, but swiftly's \`swift\` is not it" >&2
  exit 1
fi
mkdir -p "$(dirname "$marker")"
touch "$marker"
swiftly run swift test --scratch-path "$scratch" "$@" "+$swift_version"
# `swift test` builds every target, the examples included, so their pty checks can run on
# what that build left. A run with swift test arguments is for some of the tests, not all.
if [[ $# -eq 0 ]]; then
  python3 scripts/core-example-check.py "$scratch/debug/core-example"
  python3 scripts/tty-example-check.py "$scratch/debug/tty-example"
fi
"""


def linux_check(name: str, versions: list[str], args: list[str]) -> int:
    """Run the tests in the guest once per Swift release; the first failing status wins.

    A guest this call found stopped is stopped again whatever happens after, a failed
    start and a signal (see `main`) included.
    """
    vm = owned_vm(name)
    was_running = vm is not None and vm["status"] == "Running"
    status = 0
    try:
        linux_start(name)
        for version in versions:
            print(f"vm: swift test with Swift {version} in {name}", flush=True)
            result = run(
                [
                    "limactl",
                    "shell",
                    name,
                    "--",
                    "bash",
                    "-lc",
                    LINUX_TEST_SCRIPT,
                    "bash",
                    str(ROOT),
                    version,
                    *args,
                ],
                check=False,
            )
            status = status or result.returncode
    finally:
        if not was_running:
            linux_halt(name)
    return status


# Windows (UTM)

# What follows is split in two: pure functions of strings (names, `utmctl list`, leases,
# messages), which scripts/test-vm.py runs, and the commands that act on UTM and the guest.


class UtmRow(NamedTuple):
    """One line of `utmctl list`: a guest UTM.app has loaded."""

    uuid: str
    status: str
    name: str


GUEST_NAME = re.compile(re.escape(WINDOWS_PREFIX) + r"[A-Za-z0-9][A-Za-z0-9._-]*")
SNAPSHOT_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}")
UUID_PATTERN = r"[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}"
UUID_TEXT = re.compile(UUID_PATTERN)
UTM_ROW = re.compile(rf"^({UUID_PATTERN})\s+(\S+)\s+(\S.*?)\s*$")
# `lsof` also lists what indexes or backs up a disk image; only a program that runs the
# guest counts as holding it.
IGNORED_HOLDERS = ("mds", "mdworker", "fseventsd", "backupd", "cloudd", "quicklook")

# The Automation helper's exit status (scripts/utm-automation.swift). The `swift` driver
# itself exits 1 when it cannot compile the helper, which is none of these.
GRANT_GRANTED = 0
GRANT_REFUSED = 10
GRANT_UNANSWERED = 11
GRANT_NO_APP = 12
GRANT_OTHER = 13
GRANT_COMMAND = "mise run vm:windows-grant"


def valid_guest_name(name: str) -> bool:
    """A guest of this package: `swift-tern-sdk-` and a plain file name after it."""
    return GUEST_NAME.fullmatch(name) is not None


def check_snapshot_name(snapshot: str) -> str:
    """The snapshot name, which becomes one folder name under the guest's snapshots."""
    if SNAPSHOT_NAME.fullmatch(snapshot) is None:
        raise VMError(
            f"{snapshot!r} is not a snapshot name: use letters, digits, `.`, `_` and `-`, "
            "starting with a letter or digit, up to 64 characters"
        )
    return snapshot


def format_duration(seconds: float) -> str:
    return f"{seconds / 60:g} min" if seconds >= 120 else f"{seconds:g} s"


def timeout_message(step: str, seconds: float, hint: str = "") -> str:
    """What a step that outran its limit says: the step first, then what to do."""
    message = f"{step} timed out after {format_duration(seconds)}"
    return f"{message}; {hint}" if hint else message


def command_label(command: list[str]) -> str:
    """A command's program, and its subcommand for the programs that have one, for a
    message: never another argument, which may hold a script, a path or a host."""
    label = os.path.basename(command[0]) if command else "command"
    if label in ("utmctl", "limactl") and len(command) > 1:
        label += f" {command[1]}"
    return label


def failed_message(command: list[str], status: int) -> str:
    return f"{command_label(command)} failed (exit {status or 1})"


def parse_utm_list(text: str) -> list[UtmRow]:
    """The rows of `utmctl list` (`UUID Status Name`); anything else it prints is noise."""
    rows = []
    for line in text.splitlines():
        match = UTM_ROW.match(line)
        if match:
            rows.append(UtmRow(match[1].upper(), match[2], match[3]))
    return rows


def find_row(rows: list[UtmRow], uuid_text: str) -> UtmRow | None:
    return next((row for row in rows if row.uuid == uuid_text.upper()), None)


def parse_pid(text: str) -> int | None:
    """The process id in `lsappinfo info` output (`pid = 1234 token=[…]`)."""
    match = re.search(r"\bpid\s*=\s*(\d+)", text)
    return int(match[1]) if match else None


def holders_running(listing: str) -> bool:
    """Whether `lsof -F pc` output names a program that holds the disk open."""
    return any(
        line.startswith("c") and not line[1:].lower().startswith(IGNORED_HOLDERS)
        for line in listing.splitlines()
    )


def responsible_app(env: dict[str, str]) -> str:
    """The app macOS gives the Automation grant to: the one whose process tree runs the
    task. macOS puts its bundle identifier in `__CFBundleIdentifier`."""
    bundle = env.get("__CFBundleIdentifier")
    if bundle:
        return bundle
    return "the app that runs this task (the terminal, or the program that started it)"


def grant_message(code: int, app: str, detail: str = "") -> str | None:
    """What the Automation helper's exit status means for a run; None when it is granted."""
    if code == GRANT_GRANTED:
        return None
    if code == GRANT_UNANSWERED:
        return (
            f"{app} has no Automation grant for UTM, so this run sends UTM nothing. "
            f"A person runs `{GRANT_COMMAND}` once, from {app}; an agent never runs it"
        )
    if code == GRANT_REFUSED:
        return (
            f"macOS refused {app} Automation for UTM and does not ask again. A person "
            f"switches {app} on under UTM in System Settings, Privacy & Security, "
            f"Automation, or runs `{GRANT_COMMAND}`, which says what else to do; an agent "
            "never runs it"
        )
    if code == GRANT_NO_APP:
        return "UTM.app was not running when the Automation grant was checked"
    reason = detail or "it printed nothing"
    if code == GRANT_OTHER:
        return f"the Automation check failed: {reason}"
    return f"the Automation check could not run (exit {code}): {reason}"


def grant_denied_help(app: str) -> str:
    """What a person does when macOS has already answered no."""
    return (
        f"macOS answered no for {app} before, and does not ask again. Open System "
        f"Settings, Privacy & Security, Automation, find {app} and switch UTM on under "
        f"it. If {app} is not listed, `tccutil reset AppleEvents` makes macOS forget "
        "every app's Automation choice (each asks again), then run "
        f"`{GRANT_COMMAND}` once more"
    )


def explain_utmctl_error(error: str, app: str) -> str:
    """A `utmctl` failure's output, with what its status codes mean added."""
    if "-1743" in error or "-1744" in error:
        error += f"; {grant_message(GRANT_UNANSWERED, app)}"
    elif "-1712" in error:
        error += (
            "; UTM.app did not answer the Apple Event in time. A person may have to "
            "open UTM.app by hand once; an agent does not retry it"
        )
    return error


def strip_hide_noise(text: str) -> str:
    """Drop the `OSStatus error -10004` lines `utmctl --hide` prints though it succeeds
    (UTM issue 5509)."""
    return "\n".join(
        line for line in text.splitlines() if "OSStatus error -10004" not in line
    )


def start_failure(status: int, stdout: str, stderr: str) -> str | None:
    """Why `utmctl start --hide` failed; None when it succeeded, or when it printed only
    the noise `--hide` adds, so that the disk, not the status, says whether it started."""
    if status == 0:
        return None
    return strip_hide_noise(f"{stderr}\n{stdout}").strip() or None


def mac_octets(address: str) -> list[int] | None:
    try:
        return [int(octet, 16) for octet in address.split(":")]
    except ValueError:
        return None


def pick_lease(leases: str, mac: str) -> str | None:
    """The address in a `/var/db/dhcpd_leases` text for the guest with this MAC: of its
    entries, the one with the latest `lease` expiry (the file is in no order)."""
    wanted = mac_octets(mac)
    address, newest = None, -1
    # Entries look like `hw_address=1,7a:3:b1:40:2c:e0`, octets without zero padding,
    # and `lease=0x6740a1b2`.
    for block in leases.split("}"):
        fields = dict(
            line.strip().split("=", 1) for line in block.splitlines() if "=" in line
        )
        hardware = fields.get("hw_address", "").partition(",")[2]
        if not hardware or "ip_address" not in fields or mac_octets(hardware) != wanted:
            continue
        try:
            expiry = int(fields.get("lease", "0"), 16)
        except ValueError:
            expiry = 0
        if expiry >= newest:
            address, newest = fields["ip_address"], expiry
    return address


def test_timeout_seconds(minutes: str | None) -> int:
    """The deadline of a test run, from `--timeout <minutes>`."""
    if minutes is None:
        return DEFAULT_TEST_MINUTES * 60
    try:
        value = float(minutes)
    except ValueError:
        value = 0.0
    if not (math.isfinite(value) and value > 0):
        raise VMError(f"--timeout takes a number of minutes above 0, not {minutes!r}")
    return max(1, int(value * 60))


def take_leading_options(
    remote: list[str], flags: tuple[str, ...], switches: tuple[str, ...] = ()
) -> dict[str, str]:
    """Remove the `--flag value` pairs and the `--switch` words a pass-through command
    starts with, in any order; what follows is for the guest. A switch's value is empty."""
    taken: dict[str, str] = {}
    while remote:
        if remote[0] in switches:
            taken[remote[0]] = ""
            del remote[:1]
        elif len(remote) >= 2 and remote[0] in flags:
            taken[remote[0]] = remote[1]
            del remote[:2]
        else:
            break
    return taken


def pin_problems(pins: dict, swift_version: str) -> list[str]:
    """What is wrong with the pinned downloads of scripts/config/windows-vm.json: each
    needs an https address and a SHA-256, and there must be a Swift for `swift_version`."""
    entries = {
        name: pins.get(name) for name in ("git", "utmGuestTools", "visualStudio")
    }
    entries[f"swift {swift_version}"] = (pins.get("swift") or {}).get(swift_version)
    problems = []
    for name, entry in entries.items():
        if not isinstance(entry, dict):
            problems.append(f"{name} has no pin")
            continue
        if not str(entry.get("url", "")).startswith("https://"):
            problems.append(f"{name} has no https url")
        if not re.fullmatch(r"[0-9a-f]{64}", str(entry.get("sha256", ""))):
            problems.append(f"{name} has no sha256 (64 lowercase hex digits)")
    return problems


# Files, processes and a lock: nothing here sends UTM an Apple Event.


def utm_bundles() -> list[str]:
    """Every guest in UTM's documents folder, whoever made it (no Apple Events)."""
    if not UTM_DOCUMENTS.is_dir():
        return []
    return sorted(
        path.stem
        for path in UTM_DOCUMENTS.glob("*.utm")
        if (path / "config.plist").is_file()
    )


def utm_names() -> list[str]:
    """The package's own guests, the ones named `swift-tern-sdk-*`."""
    return [name for name in utm_bundles() if name.startswith(WINDOWS_PREFIX)]


def utm_bundle(name: str) -> Path:
    bundle = UTM_DOCUMENTS / f"{name}.utm"
    if not (bundle / "config.plist").is_file():
        raise VMError(
            f"no UTM virtual machine named {name}; "
            "`mise run vm:windows-create --import <bundle.utm>` adds one"
        )
    return bundle


def utm_config(name: str) -> dict:
    with open(utm_bundle(name) / "config.plist", "rb") as file:
        return plistlib.load(file)


def utm_uuid(name: str) -> str:
    """The guest's UUID from its bundle's `config.plist`: what `utmctl` is addressed by,
    never a display name another registered guest could share."""
    value = str(utm_config(name).get("Information", {}).get("UUID", ""))
    if not UUID_TEXT.fullmatch(value):
        raise VMError(f"{name}'s config.plist has no valid Information.UUID")
    return value.upper()


def disk_images(name: str) -> list[Path]:
    data = utm_bundle(name) / "Data"
    return sorted([*data.glob("*.qcow2"), *data.glob("*.img")])


def guest_running(name: str) -> bool:
    """Whether a program holds the guest's disk open, which only a running guest does
    (`lsof`; UTM is not asked)."""
    images = disk_images(name)
    if not images:
        return False
    result = run(
        ["lsof", "-F", "pc", "--", *map(str, images)],
        check=False,
        capture=True,
        timeout=LSOF_TIMEOUT,
        step=f"lsof of {name}'s disk",
    )
    return holders_running(result.stdout)


def guests_running() -> list[str]:
    """The guests in UTM's folder, whoever's they are, whose disks are held open."""
    return [name for name in utm_bundles() if guest_running(name)]


def utm_record() -> tuple[int, bool] | None:
    """`(pid, hidden)` of a running UTM.app, from LaunchServices' full record
    (`lsappinfo info`, never `-only`, whose answers are not this record): a name in the
    header, `"UTM" ASN:0x0-0x61c61c: (hidden)`, and a pid. Anything else is not running
    yet, and the launch wait polls through it."""
    text = output(["lsappinfo", "info", UTM_BUNDLE_ID], timeout=LSOF_TIMEOUT)
    header = text.splitlines()[0] if text.strip() else ""
    pid = parse_pid(text)
    if not header.startswith('"') or "ASN:" not in header or pid is None:
        return None
    return pid, "(hidden)" in header


def utm_app() -> str | None:
    """`None` when UTM.app is not running, else "hidden" or "visible"."""
    # A launch nothing activated runs hidden, as does one the user hid; an activated UTM
    # has no state.
    record = utm_record()
    if record is None:
        return None
    return "hidden" if record[1] else "visible"


def utm_pid() -> int | None:
    record = utm_record()
    return record[0] if record else None


def frontmost_bundle_id() -> str | None:
    asn = output(["lsappinfo", "front"], timeout=LSOF_TIMEOUT).strip()
    info = (
        output(["lsappinfo", "info", "-only", "bundleid", asn], timeout=LSOF_TIMEOUT)
        if asn
        else ""
    )
    match = re.search(r'bundleID="([^"]+)"', info)
    return match.group(1) if match else None


@contextlib.contextmanager
def uninterruptible() -> Iterator[None]:
    """Ignore SIGINT, SIGTERM and SIGHUP while a cleanup runs: a second signal must not
    cut it short."""
    numbers = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)
    previous = {number: signal.signal(number, signal.SIG_IGN) for number in numbers}
    try:
        yield
    finally:
        for number, handler in previous.items():
            signal.signal(number, handler)


@contextlib.contextmanager
def guest_lock(name: str, command: str) -> Iterator[None]:
    """Hold the guest's exclusive lock, waiting (and saying for whom) while another
    command holds it, up to LOCK_TIMEOUT. The lock file names the holder; the kernel
    drops the lock when its process ends, however it ends."""
    (VM_ROOT / "utm").mkdir(parents=True, exist_ok=True)
    with open(VM_ROOT / "utm" / f"{name}.lock", "a+", encoding="utf-8") as handle:
        deadline = time.monotonic() + LOCK_TIMEOUT
        holder = None
        while True:
            try:
                fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                if holder is None:
                    handle.seek(0)
                    holder = handle.read().strip() or "another command"
                    print(f"vm: {name} is in use by {holder}; waiting for it", flush=True)
                if time.monotonic() > deadline:
                    raise VMError(
                        timeout_message(
                            f"waiting for {name}", LOCK_TIMEOUT, f"{holder} still holds it"
                        )
                    ) from None
                time.sleep(2)
        if holder is not None:
            print(f"vm: {name} is free; continuing", flush=True)
        handle.seek(0)
        handle.truncate()
        handle.write(f"{command} (process {os.getpid()}, from {ROOT})\n")
        handle.flush()
        try:
            yield
        finally:
            handle.truncate(0)


def wait_until(done: Callable[[], bool], timeout: float, what: str) -> None:
    deadline = time.monotonic() + timeout
    while not done():
        if time.monotonic() > deadline:
            raise VMError(timeout_message(f"waiting for {what}", timeout))
        time.sleep(2)


# UTM.app: launched in the background, checked for the Automation grant without a prompt,
# and quit again by the run that launched it.


@dataclasses.dataclass
class UtmRun:
    """What this run did to UTM.app, so that it can be undone."""

    launched_pid: int | None = None  # the UTM.app this run launched, if it did
    authorized: bool = False  # the Automation grant is held (checked without asking)
    answering: bool = False  # UTM.app answered `utmctl list`
    last_error: str = ""  # what `utmctl list` last printed when it failed


UTM_RUN = UtmRun()


def utmctl(*args: str, check: bool = True, timeout: float = UTM_CALL_TIMEOUT):
    """Run `utmctl`, bounded by `timeout`; a failure carries what it printed."""
    step = f"utmctl {args[0]}"
    result = run([UTMCTL, *args], check=False, capture=True, timeout=timeout, step=step)
    if check and result.returncode:
        error = ((result.stderr or "") + (result.stdout or "")).strip()
        error = explain_utmctl_error(error, responsible_app(os.environ))
        raise VMError(f"{step} failed (exit {result.returncode}): {error}")
    return result


def automation_check(*, ask: bool = False) -> tuple[int, str]:
    """The Automation helper's exit status and what it printed. Without `ask` macOS is
    never asked and nothing appears on screen; UTM.app must be running."""
    require("swift")
    args = ["swift", str(UTM_AUTOMATION), *(["--ask"] if ask else [])]
    result = run(
        args,
        check=False,
        capture=True,
        timeout=GRANT_ASK_TIMEOUT if ask else GRANT_CHECK_TIMEOUT,
        step="the Automation check (scripts/utm-automation.swift)",
    )
    return result.returncode, result.stderr.strip()


def utm_launch() -> None:
    """Launch UTM.app in the background; it is neither activated nor brought forward. The
    process that first shows as running is the one this run launched: only that one is
    quit again, never another that replaces it."""
    run(["open", "-g", str(UTM_APP)], timeout=OPEN_TIMEOUT, step="open -g UTM.app")
    deadline = time.monotonic() + UTM_LAUNCH_TIMEOUT
    while (pid := utm_pid()) is None:
        if time.monotonic() > deadline:
            raise VMError(
                timeout_message(
                    "the launch of UTM.app",
                    UTM_LAUNCH_TIMEOUT,
                    "if UTM.app opens anyway, quit it by hand; this run does not",
                )
            )
        time.sleep(0.5)
    UTM_RUN.launched_pid = pid
    print("vm: launched UTM.app in the background")


def utm_probe(seconds: float) -> list[UtmRow] | None:
    """`utmctl list` until UTM.app answers or `seconds` pass (then None). UTM.app is
    never launched here: `utmctl` itself would launch it, hidden."""
    deadline = time.monotonic() + seconds
    while utm_app() is not None:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            return None
        try:
            result = subprocess.run(
                [UTMCTL, "list"],
                capture_output=True,
                text=True,
                timeout=min(remaining, UTM_PROBE_TIMEOUT),
            )
        except subprocess.TimeoutExpired:
            continue
        if result.returncode == 0:
            return parse_utm_list(result.stdout)
        UTM_RUN.last_error = explain_utmctl_error(
            (result.stderr + result.stdout).strip(), responsible_app(os.environ)
        )
        time.sleep(1)
    raise VMError("UTM.app quit while this run waited for it")


def utm_activate_once() -> list[UtmRow] | None:
    """Activate UTM.app, the one thing that makes it answer when it stayed silent in the
    background, then hand focus back to the app that had it and hide UTM.app."""
    front = frontmost_bundle_id()
    back = front if front and front != UTM_BUNDLE_ID else None
    print(
        "vm: UTM.app did not answer in the background; activating it once "
        f"(focus returns to {back})"
        if back
        else "vm: UTM.app did not answer in the background; activating it once "
        "(no other app was frontmost, so focus is not handed back)"
    )
    try:
        run(["open", "-a", str(UTM_APP)], timeout=OPEN_TIMEOUT, step="open -a UTM.app")
        return utm_probe(UTM_ANSWER_TIMEOUT)
    finally:
        if back:
            run(["open", "-b", back], check=False, timeout=OPEN_TIMEOUT, step="open -b")
            print("vm: UTM.app was activated once and focus was handed back")
        else:
            print("vm: UTM.app was activated once")
        hide = run(
            ["swift", str(UTM_AUTOMATION), "--hide"],
            check=False,
            capture=True,
            timeout=GRANT_CHECK_TIMEOUT,
            step="hiding UTM.app (scripts/utm-automation.swift)",
        )
        print("vm: UTM.app is hidden" if hide.returncode == 0 else "vm: UTM.app could not be hidden")


def utm_ensure() -> list[UtmRow]:
    """Make UTM.app answer `utmctl`, with no prompt and no focus change unless it must.

    Launch it in the background when it is not running, check without asking that the
    app running this task holds the Automation grant (a missing grant stops the run, and
    quits a UTM.app this run launched), then `utmctl list` with a timeout; UTM.app is
    activated once, and focus handed back, only when it stays silent. Returns the guests
    UTM.app lists.
    """
    if UTM_RUN.answering:
        return parse_utm_list(utmctl("list").stdout)
    if not UTM_APP.is_dir():
        raise VMError("UTM.app is not installed: run `brew install --cask utm`")
    try:
        if utm_app() is None:
            utm_launch()
        if not UTM_RUN.authorized:
            code, detail = automation_check()
            message = grant_message(code, responsible_app(os.environ), detail)
            if message:
                raise VMError(message)
            UTM_RUN.authorized = True
        rows = utm_probe(UTM_ANSWER_TIMEOUT)
        if rows is None:
            rows = utm_activate_once()
        if rows is None:
            last = f" (last answer: {UTM_RUN.last_error})" if UTM_RUN.last_error else ""
            raise VMError(
                f"UTM.app answered `utmctl list` neither in the background nor within "
                f"{UTM_ANSWER_TIMEOUT} s of being activated once{last}"
            )
    except VMError as error:
        note = utm_release()
        raise VMError(f"{error}. {note}" if note else str(error)) from None
    UTM_RUN.answering = True
    return rows


def utm_quit() -> bool:
    """Quit UTM.app, and say whether there was one. By Apple Event when the grant is held,
    else, for a UTM.app this run launched, by SIGTERM to its pid: it has no guest this run
    started. One that was already open is never signalled."""
    pid = utm_pid()
    if pid is None:
        return False
    ours = pid == UTM_RUN.launched_pid
    if UTM_RUN.authorized or (not ours and automation_check()[0] == GRANT_GRANTED):
        try:
            run(
                ["osascript", "-e", f'tell application id "{UTM_BUNDLE_ID}" to quit'],
                check=False,
                timeout=UTM_QUIT_TIMEOUT,
                step="osascript quit of UTM.app",
            )
        except VMError as error:
            print(f"vm: {error}")  # a UTM.app this run launched is signalled below
        wait_gone(pid)
    if utm_pid() == pid:
        if not ours:
            raise VMError(
                "UTM.app is open and this run may not quit it: quit it by hand, then run "
                "the task again"
            )
        os.kill(pid, signal.SIGTERM)
        wait_gone(pid)
    if utm_pid() == pid:
        raise VMError(f"UTM.app (process {pid}) did not quit within {UTM_QUIT_TIMEOUT} s")
    return True


def wait_gone(pid: int) -> None:
    deadline = time.monotonic() + UTM_QUIT_TIMEOUT
    while utm_pid() == pid and time.monotonic() < deadline:
        time.sleep(0.5)


def utm_running_guests() -> list[str]:
    """The guests running in UTM.app: by their open disks, and, when UTM.app answers,
    by `utmctl list`, which also knows guests registered from outside UTM's folder."""
    names = guests_running()
    if UTM_RUN.answering:
        try:
            rows = parse_utm_list(utmctl("list").stdout)
        except VMError:
            rows = []
        names += [r.name for r in rows if r.status != "stopped" and r.name not in names]
    return names


def utm_release() -> str:
    """Quit the UTM.app this run launched, unless a guest runs in it. Only the process this
    run first saw checked in counts: another UTM.app that replaced it is never signalled.
    Returns what to say about it: nothing when this run launched none."""
    pid = UTM_RUN.launched_pid
    if pid is None:
        return ""
    current = utm_pid()
    if current != pid:
        UTM_RUN.launched_pid = None
        if current is None:
            return ""
        return (
            f"the UTM.app now running (process {current}) is not the one this run launched "
            f"(process {pid}); it was left open"
        )
    running = utm_running_guests()
    if running:
        return f"UTM.app, which this run launched, stays open: {', '.join(running)} is running"
    try:
        utm_quit()
    except VMError as error:
        return (
            f"UTM.app (process {pid}), which this run launched, is still running with no "
            f"guest in it: {error}"
        )
    UTM_RUN.launched_pid = None
    return "UTM.app, which this run launched, was quit"


@contextlib.contextmanager
def utm_run() -> Iterator[None]:
    """Whatever a Windows command does, a UTM.app it launched is quit when it ends, unless
    a guest runs in it, and the message says what was left running."""
    try:
        yield
    finally:
        with uninterruptible():
            note = utm_release()
            if note:
                print(f"vm: {note}")


def utm_quit_when_alone(name: str) -> None:
    """Quit UTM.app unless a guest that is not `name` runs in it: that one is not ours."""
    busy = [other for other in utm_running_guests() if other != name]
    if busy:
        print(f"vm: UTM.app stays open: {', '.join(busy)} is running")
    elif utm_quit():
        print("vm: UTM.app quit")


def utm_quit_to_rescan(action: str) -> None:
    """UTM.app reads its documents folder only when it launches, so it must not be running
    to `action`: a person quits it by hand."""
    if utm_app() is None:
        return
    running = guests_running()
    if running:
        raise VMError(
            f"{', '.join(running)} is running; stop it first, UTM.app has to be quit "
            f"to {action}"
        )
    raise VMError(
        f"UTM.app is open and has to be quit to {action}: quit it by hand, then "
        "run the task again"
    )


def windows_name(args: argparse.Namespace) -> str:
    """`--name`, then $TERN_SDK_WINDOWS_VM_NAME, then the one `swift-tern-sdk-*` guest."""
    name = getattr(args, "name", None) or os.environ.get("TERN_SDK_WINDOWS_VM_NAME")
    if not name and args.command != "windows-create":
        names = utm_names()
        name = names[0] if len(names) == 1 and WINDOWS_DEFAULT_NAME not in names else None
    name = name or WINDOWS_DEFAULT_NAME
    # No variable or argument may point a task at a guest this package did not make.
    if not valid_guest_name(name):
        raise VMError(
            f"{name!r} is not a guest of this package: its name starts with "
            f"{WINDOWS_PREFIX} and holds only letters, digits, `.`, `_` and `-`"
        )
    return name


# SSH: a key of the package's own and a generated config under ~/.config/swift-tern-sdk;
# nothing edits ~/.ssh/config.


def ensure_key() -> None:
    if not SSH_KEY.exists():
        CONFIG_DIR.mkdir(mode=0o700, parents=True, exist_ok=True)
        run(
            [
                "ssh-keygen",
                "-q",
                "-t",
                "ed25519",
                "-N",
                "",
                "-C",
                "swift-tern-sdk-vm",
                "-f",
                str(SSH_KEY),
            ],
            timeout=SSH_PROBE_TIMEOUT,
            step="ssh-keygen",
        )
        print(f"vm: generated {SSH_KEY}")


def forget_host_key(name: str) -> None:
    if KNOWN_HOSTS.exists():
        run(
            ["ssh-keygen", "-q", "-R", name, "-f", str(KNOWN_HOSTS)],
            capture=True,
            check=False,
            timeout=SSH_PROBE_TIMEOUT,
            step="ssh-keygen -R",
        )
        Path(f"{KNOWN_HOSTS}.old").unlink(missing_ok=True)


def proxy_script(resolve: str, nc: str = "/usr/bin/nc") -> str:
    """The shell script of a guest's ProxyCommand: `nc` to the address `resolve` prints,
    port 22. With no address it fails, and never runs `nc`: `nc "" 22` connects to this
    Mac's own sshd, which ssh would then record as the guest's host key."""
    return (
        f'address=$({resolve}) || exit 1; [ -n "$address" ] || exit 1; '
        f'exec {shlex.quote(nc)} "$address" 22'
    )


def write_ssh_config(extra_keys: list[Path] | None = None) -> None:
    """Write a Host entry for every guest of the package; the key is ours, plus `extra_keys`.

    Each entry's ProxyCommand runs this checkout's script, so the file names the checkout
    that wrote it last; a task run from another checkout writes it again."""
    ensure_key()
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    KNOWN_HOSTS.touch(mode=0o600, exist_ok=True)
    lines = [
        "# Generated by scripts/vm.py (mise run vm:*); edits are overwritten.\n",
        f"# Use it with `ssh -F {SSH_CONFIG} <vm>`, or Include it from ~/.ssh/config.\n",
    ]
    for name in utm_names():
        resolve = (
            f"{shlex.quote(sys.executable)} {shlex.quote(__file__)} "
            f"windows-ip --name {shlex.quote(name)}"
        )
        connect = proxy_script(resolve)
        lines += [
            f"\nHost {name}\n",
            f"  User {WINDOWS_USER}\n",
            f"  ProxyCommand /bin/sh -c {shlex.quote(connect)}\n",
            *(f'  IdentityFile "{key}"\n' for key in [SSH_KEY, *(extra_keys or [])]),
            "  IdentitiesOnly yes\n",
            f"  HostKeyAlias {name}\n",
            "  StrictHostKeyChecking accept-new\n",
            f'  UserKnownHostsFile "{KNOWN_HOSTS}"\n',
            "  ServerAliveInterval 30\n",
            "  LogLevel ERROR\n",
        ]
    temporary = SSH_CONFIG.with_suffix(".tmp")
    temporary.write_text("".join(lines), encoding="utf-8")
    temporary.chmod(0o600)
    temporary.replace(SSH_CONFIG)


def ssh_args(name: str, *options: str) -> list[str]:
    return ["ssh", "-F", str(SSH_CONFIG), *options, name]


def ssh_probe(name: str) -> tuple[bool, str]:
    """Whether the guest's SSH server accepts our key, and what ssh said when not. ssh's
    errors go to a file: a killed ssh leaves its proxy holding a pipe."""
    options = ["-o", "ConnectTimeout=10", "-o", "BatchMode=yes"]
    with tempfile.TemporaryFile() as log:
        try:
            result = subprocess.run(
                [*ssh_args(name, *options), "exit 0"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=log,
                timeout=SSH_PROBE_TIMEOUT,
            )
        except subprocess.TimeoutExpired:
            return False, f"no answer within {SSH_PROBE_TIMEOUT} s"
        except FileNotFoundError:
            raise VMError("required command is missing: ssh") from None
        log.seek(0)
        return result.returncode == 0, log.read().decode(errors="replace").strip()


def reject_wrong_host_key(name: str, detail: str) -> None:
    """Stop a run whose probe ssh refused for the host key: it is neither a guest that
    does not answer nor one that wants a password, and waiting does not change it."""
    if "Host key verification failed" in detail or "HOST IDENTIFICATION HAS CHANGED" in detail:
        raise VMError(
            f"the host key recorded for {name} in {KNOWN_HOSTS} differs from the one it "
            "offers (ssh: Host key verification failed). The record may be of another "
            "machine. If this is the guest, forget it and run the task again:\n"
            f"  ssh-keygen -R {name} -f {KNOWN_HOSTS}"
        )


def ssh_answers(name: str) -> bool:
    answered, detail = ssh_probe(name)
    if not answered:
        reject_wrong_host_key(name, detail)
    return answered


def wait_for_ssh(name: str) -> None:
    """Wait until the guest's SSH server accepts a key."""
    deadline = time.monotonic() + BOOT_TIMEOUT
    while True:
        answered, detail = ssh_probe(name)
        if answered:
            return
        reject_wrong_host_key(name, detail)
        if time.monotonic() > deadline:
            raise VMError(
                timeout_message(f"waiting for {name}'s SSH server", BOOT_TIMEOUT, detail)
            )
        time.sleep(5)


def port_open(host: str, port: int) -> bool:
    """Whether `host` accepts a connection on `port`. `/usr/bin/nc` asks: macOS lets
    Apple's own tools reach the local network where a Python socket may get `No route
    to host`."""
    result = run(
        ["/usr/bin/nc", "-z", "-G", str(PORT_PROBE_TIMEOUT), host, str(port)],
        check=False,
        capture=True,
        timeout=PORT_PROBE_TIMEOUT + 7,
        step=f"the probe of {host} port {port}",
    )
    return result.returncode == 0


def wait_for_port(name: str, port: int, timeout: int) -> bool:
    """Wait for the guest to listen on `port`; false when it does not within `timeout`."""
    deadline = time.monotonic() + timeout
    while True:
        try:
            address = windows_ip(name)
        except VMError:
            address = None  # no lease yet: the guest is still booting
        if address is not None and port_open(address, port):
            return True
        if time.monotonic() > deadline:
            return False
        time.sleep(3)


def windows_ip(name: str) -> str:
    """The guest's IPv4 address from the host's DHCP lease, by the MAC address in the
    bundle's `config.plist`. UTM is not asked, so this task sends it nothing."""
    mac = utm_config(name)["Network"][0]["MacAddress"]
    leases = DHCPD_LEASES.read_text(encoding="utf-8") if DHCPD_LEASES.exists() else ""
    address = pick_lease(leases, mac)
    if address is None:
        raise VMError(
            f"no address for {name} ({mac}): it has not booted on this host yet, "
            "or its lease in /var/db/dhcpd_leases expired"
        )
    return address


# Start, stop, create and delete


def windows_start(name: str) -> None:
    if guest_running(name):
        print(f"vm: {name} is already running")
    else:
        rows = utm_ensure()
        guest = utm_uuid(name)
        row = find_row(rows, guest)
        if row is None:
            raise VMError(
                f"UTM.app does not list {name} ({guest}): it loads the bundles in its "
                "documents folder when it launches, so quit UTM.app by hand and the "
                "task runs again"
            )
        if row.status != "started":
            # `--hide` opens no window; it makes utmctl print `OSStatus error -10004`
            # twice though it succeeds (UTM issue 5509), which `start_failure` ignores.
            result = utmctl("start", "--hide", guest, check=False, timeout=UTM_START_TIMEOUT)
            failure = start_failure(result.returncode, result.stdout, result.stderr)
            if failure:
                failure = explain_utmctl_error(failure, responsible_app(os.environ))
                raise VMError(f"utmctl start {name} failed: {failure}")
        wait_until(lambda: guest_running(name), UTM_START_TIMEOUT, f"{name} to start")
    write_ssh_config()
    print(f"vm: {name} is started")


def windows_stop(name: str, *, force: bool = False, quit_app: bool = False) -> None:
    if guest_running(name):
        write_ssh_config()
        if force:
            utm_ensure()
            # `utmctl stop` defaults to this power-off event.
            utmctl("stop", "--force", utm_uuid(name))
        elif ssh_answers(name):
            # Windows ignores the ACPI request now and then; `shutdown` never does.
            try:
                run(
                    [*ssh_args(name), "shutdown /s /f /t 0"],
                    check=False,
                    timeout=SSH_PROBE_TIMEOUT,
                    step=f"the shutdown request to {name} over SSH",
                )
            except VMError as error:
                print(f"vm: {error}; waiting for {name} to stop anyway")
        else:
            utm_ensure()
            utmctl("stop", "--request", utm_uuid(name))
        wait_until(lambda: not guest_running(name), UTM_TIMEOUT, f"{name} to stop")
    print(f"vm: {name} is stopped")
    if quit_app:
        utm_quit_when_alone(name)


def random_mac() -> str:
    octets = [secrets.randbits(8) for _ in range(6)]
    octets[0] = (octets[0] & 0xFC) | 0x02  # locally administered, unicast
    return ":".join(f"{octet:02X}" for octet in octets)


def clone_path(source: Path, target: Path) -> None:
    """Copy with APFS clonefile when possible (instant, shares blocks), else bytewise."""
    if run(["cp", "-Rc", str(source), str(target)], check=False, capture=True).returncode:
        shutil.rmtree(target, ignore_errors=True)
        if target.exists():
            target.unlink()
        run(["cp", "-R", str(source), str(target)])


def windows_create(name: str, bundle: Path) -> None:
    """Add a guest to UTM: a copy of a bundle, with a fresh UUID and MAC address."""
    target = UTM_DOCUMENTS / f"{name}.utm"
    if target.exists():
        raise VMError(f"{target} already exists")
    if not (bundle / "config.plist").is_file():
        raise VMError(f"{bundle} is not a UTM bundle")
    utm_quit_to_rescan("add a bundle")
    UTM_DOCUMENTS.mkdir(parents=True, exist_ok=True)
    print(f"vm: copying {bundle} to {target}")
    clone_path(bundle, target)
    config = utm_config(name)
    config["Information"]["Name"] = name
    config["Information"]["UUID"] = str(uuid.uuid4()).upper()
    for interface in config.get("Network", []):
        interface["MacAddress"] = random_mac()
    with open(target / "config.plist", "wb") as file:
        plistlib.dump(config, file, sort_keys=True)
    print(f"vm: created {name}; `mise run vm:windows-provision` is next")


def windows_delete(name: str) -> None:
    bundle = utm_bundle(name)
    if guest_running(name):
        raise VMError(f"{name} is running; stop it first")
    # UTM lists its bundles from memory; the next launch scans the folder again.
    utm_quit_to_rescan("delete a bundle")
    shutil.rmtree(bundle)
    forget_host_key(name)
    write_ssh_config()
    print(f"vm: deleted {name}")
    if utm_snapshots(name).exists():
        print(f"vm: its snapshots stay in {utm_snapshots(name)}; remove them by hand")


def windows_grant() -> int:
    """A person's step, once: show macOS's Automation prompt for UTM on purpose, so that
    later runs find the grant and ask nothing. UTM.app is launched in the background for
    it (macOS answers only for a running app) and quit afterwards."""
    require("swift")
    if not UTM_APP.is_dir():
        raise VMError("UTM.app is not installed: run `brew install --cask utm`")
    app = responsible_app(os.environ)
    if utm_app() is None:
        utm_launch()
    print(f"vm: macOS asks whether {app} may control UTM; answer the prompt on screen")
    code, detail = automation_check(ask=True)
    if code == GRANT_GRANTED:
        UTM_RUN.authorized = True
        print(f"vm: {app} may control UTM; runs from it send UTM Apple Events without a prompt")
        return 0
    if code == GRANT_REFUSED:
        print(f"vm: {grant_denied_help(app)}", file=sys.stderr)
    else:
        print(f"vm: {grant_message(code, app, detail)}", file=sys.stderr)
    return 1


# Provision, push and test


def powershell(script: str) -> list[str]:
    """A PowerShell invocation that survives Windows OpenSSH's cmd.exe quoting."""
    encoded = base64.b64encode(script.encode("utf-16-le")).decode()
    return ["powershell", "-NoProfile", "-EncodedCommand", encoded]


def ps_quote(value: str) -> str:
    """A single-quoted PowerShell string literal."""
    return "'" + value.replace("'", "''") + "'"


def decode_clixml(blob: str) -> str:
    """The error and warning records of a CLIXML blob as text; the rest is noise."""
    lines = []
    for body in re.findall(r'<S S="(?:Error|warning)">(.*?)</S>', blob, re.S):
        text = html.unescape(body).replace("_x000D__x000A_", "\n").replace("_x000A_", "\n")
        lines.append(text if text.endswith("\n") else text + "\n")
    return "".join(lines)


def relay_powershell_stderr(pipe) -> None:
    """Print a guest PowerShell's stderr, decoding what sshd makes it serialize.

    Without a console, PowerShell wraps its error, warning, information and progress
    streams in CLIXML on stderr, so every Write-Host would otherwise appear twice.
    """
    blob = ""
    for raw in iter(pipe.readline, b""):
        line = raw.decode(errors="replace")
        if blob or line.startswith("<Objs "):
            blob += line
            if "</Objs>" in line:
                sys.stderr.write(decode_clixml(blob))
                blob = ""
        elif not line.startswith("#< CLIXML"):
            sys.stderr.write(line)
        sys.stderr.flush()
    if blob:
        sys.stderr.write(decode_clixml(blob))
        sys.stderr.flush()


def stop_process(process: subprocess.Popen) -> None:
    """End a child that outran its limit or was interrupted."""
    process.terminate()
    try:
        process.wait(timeout=10)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()


def windows_run(
    name: str,
    *command: str,
    check: bool = True,
    timeout: float | None = None,
    step: str = "a command in the guest",
    hint: str = "",
):
    """Run a command in the guest over SSH, relaying stderr through the decoder. One
    that outruns `timeout`, or is interrupted, is ended, and the first fails with `step`
    named."""
    process = subprocess.Popen([*ssh_args(name), *command], stderr=subprocess.PIPE)
    # A daemon: a proxy that outlives a killed ssh keeps the pipe open.
    relay = threading.Thread(
        target=relay_powershell_stderr, args=(process.stderr,), daemon=True
    )
    relay.start()
    try:
        returncode = process.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        stop_process(process)
        raise VMError(timeout_message(step, timeout or 0, hint)) from None
    except BaseException:
        stop_process(process)
        raise
    relay.join()
    if check and returncode:
        raise subprocess.CalledProcessError(returncode, process.args)
    return subprocess.CompletedProcess(process.args, returncode)


def windows_guest(name: str, script: str, **options):
    """Run a PowerShell script in the guest, streaming its output."""
    return windows_run(name, *powershell(script), **options)


def windows_reboot(name: str) -> None:
    try:
        run(
            [*ssh_args(name), "shutdown /r /t 0"],
            check=False,
            timeout=SSH_PROBE_TIMEOUT,
            step=f"the reboot request to {name} over SSH",
        )
    except VMError as error:
        print(f"vm: {error}; waiting for {name} to go down anyway")
    address = windows_ip(name)
    deadline = time.monotonic() + UTM_TIMEOUT
    while port_open(address, 22):
        if time.monotonic() > deadline:
            raise VMError(timeout_message(f"waiting for {name} to go down", UTM_TIMEOUT))
        time.sleep(3)
    wait_for_ssh(name)


def load_pins() -> dict:
    return json.loads(WINDOWS_CONFIG.read_text(encoding="utf-8"))


def keys_refused(detail: str) -> bool:
    """Whether what `ssh` printed says sshd answered and took none of our keys."""
    return "Permission denied" in detail


def silent_port_message(name: str, seconds: float) -> str:
    """What a guest whose port 22 never opened says: what was seen, and the causes that
    fit it, none of them asserted."""
    try:
        seen = f"got the address {windows_ip(name)}"
    except VMError:
        seen = "got no address (no lease for its MAC address in /var/db/dhcpd_leases)"
    return (
        f"{name} {seen}, and nothing listened on port 22 for {format_duration(seconds)}. "
        "It may still be booting: run `mise run vm:windows-provision` again. Or it has no "
        "SSH server: in the guest, "
        "open an elevated PowerShell and run\n"
        "  Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0; "
        "Set-Service sshd -StartupType Automatic; Start-Service sshd\n"
        f"then rerun `mise run vm:windows-provision`; it asks for {WINDOWS_USER}'s "
        "password once and installs its key."
    )


def first_contact(name: str) -> bool:
    """Reach a guest that may still be booting: true when sshd accepts one of the keys of
    the SSH config, false when it answers and refuses them all (the password path). A
    guest whose port 22 stays closed for BOOT_TIMEOUT fails. The key is asked again once
    the port opens, since a clone trusts the bootstrap keys, and sshd may still be
    starting when the port opens."""
    answered, detail = ssh_probe(name)
    reject_wrong_host_key(name, detail)
    if not answered and not keys_refused(detail):
        if not wait_for_port(name, 22, BOOT_TIMEOUT):
            raise VMError(silent_port_message(name, BOOT_TIMEOUT))
        deadline = time.monotonic() + SSH_SETTLE_TIMEOUT
        while True:
            answered, detail = ssh_probe(name)
            reject_wrong_host_key(name, detail)
            if answered or keys_refused(detail):
                break
            if time.monotonic() > deadline:
                raise VMError(
                    timeout_message(f"the first SSH login to {name}", SSH_SETTLE_TIMEOUT, detail)
                )
            time.sleep(3)
    return answered


def windows_provision(name: str, bootstrap_keys: list[Path]) -> None:
    """Converge the guest on the Swift release `.swift-version` names; reboots as needed."""
    swift_version = floor_swift_version()
    problems = pin_problems(load_pins(), swift_version)
    if problems:
        raise VMError(f"{WINDOWS_CONFIG.relative_to(ROOT)}: {'; '.join(problems)}")
    # A guest imported from a bundle trusts the keys its source did, not ours yet: they
    # let the first run in, and the provisioning script authorizes our own key.
    write_ssh_config(bootstrap_keys)
    if not first_contact(name):
        print(f"vm: {name} asks for a password until its key is installed")
    script = f"{WINDOWS_TEMP}/{WINDOWS_PROVISION_SCRIPT.name}"
    key = f"{WINDOWS_TEMP}/{SSH_KEY.name}.pub"
    config = f"{WINDOWS_TEMP}/{WINDOWS_CONFIG.name}"
    run(
        [
            "scp",
            "-F",
            str(SSH_CONFIG),
            str(WINDOWS_PROVISION_SCRIPT),
            str(WINDOWS_CONFIG),
            str(SSH_KEY.with_suffix(".pub")),
            f"{name}:{WINDOWS_TEMP}/",
        ],
        timeout=DELIVERY_TIMEOUT,
        step=f"scp of the provisioning files to {name}",
    )
    command = (
        f"powershell -NoProfile -ExecutionPolicy Bypass -File {script} "
        f"-ExpectedSwiftVersion {swift_version} -AuthorizedKeyPath {key} "
        f"-ConfigPath {config}"
    )
    for attempt in range(1, 6):
        print(f"vm: provisioning {name} (pass {attempt})")
        result = windows_run(
            name,
            command,
            check=False,
            timeout=PROVISION_TIMEOUT,
            step=f"provisioning pass {attempt} in {name}",
        )
        if result.returncode == 0:
            print(f"vm: {name} is provisioned (Swift {swift_version})")
            return
        if result.returncode != 100:
            raise VMError(f"provisioning {name} failed (exit {result.returncode})")
        print(f"vm: {name} needs a reboot; rebooting and continuing")
        windows_reboot(name)
    raise VMError(f"{name} still wanted a reboot after 5 passes; see {WINDOWS_TEMP}")


def source_paths() -> list[str]:
    """Tracked plus untracked-but-not-ignored paths, what a push delivers."""
    listing = output(
        [
            "git",
            "-C",
            str(ROOT),
            "ls-files",
            "-z",
            "--cached",
            "--others",
            "--exclude-standard",
        ]
    )
    return [
        path for path in listing.split("\0") if path and os.path.lexists(ROOT / path)
    ]


def windows_deliver(name: str) -> None:
    """Deliver the working tree to the guest's checkout; the guest is already reachable."""
    started = time.monotonic()
    with tempfile.TemporaryDirectory() as scratch:
        archive = Path(scratch) / "swift-tern-sdk-source.tar.gz"
        paths = source_paths()
        with tarfile.open(archive, "w:gz") as tar:
            for path in paths:
                tar.add(ROOT / path, arcname=path, recursive=False)
        print(f"vm: delivering {len(paths)} paths to {name}:~/{WINDOWS_CHECKOUT}")
        remote = f"{WINDOWS_TEMP}/swift-tern-sdk-source-{os.getpid()}.tar.gz"
        run(
            ["scp", "-F", str(SSH_CONFIG), str(archive), f"{name}:{remote}"],
            timeout=DELIVERY_TIMEOUT,
            step=f"scp of the working tree to {name}",
        )
    # The checkout is a Git repository whose index records the last delivery, so paths
    # the host no longer has are removed, and ignored paths (`.build`) stay. Nothing is
    # removed before the archive has been listed and extracted without error.
    windows_guest(
        name,
        f"""
$ErrorActionPreference = "Stop"
$archive = {ps_quote(remote)}
$checkout = Join-Path $env:USERPROFILE {ps_quote(WINDOWS_CHECKOUT)}
New-Item -ItemType Directory -Force $checkout | Out-Null
Set-Location $checkout
if (-not (Test-Path .git)) {{
    git init -q
    if ($LASTEXITCODE) {{ throw "git init failed with exit code $LASTEXITCODE" }}
}}
$listing = @(tar -tzf $archive)
if ($LASTEXITCODE) {{ throw "tar could not list the archive (exit code $LASTEXITCODE)" }}
tar -xzf $archive
if ($LASTEXITCODE) {{ throw "tar failed with exit code $LASTEXITCODE" }}
$delivered = [Collections.Generic.HashSet[string]]::new([string[]]$listing)
foreach ($path in @(git -c core.quotePath=false ls-files)) {{
    if (-not $delivered.Contains($path)) {{
        Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    }}
}}
# The index only records deliveries; never let Git rewrite line endings on the way in.
git -c core.autocrlf=false add -A
if ($LASTEXITCODE) {{ throw "git add failed with exit code $LASTEXITCODE" }}
Remove-Item $archive -Force
""",
        timeout=DELIVERY_TIMEOUT,
        step=f"the delivery script in {name}",
    )
    print(
        f"vm: {name}:~/{WINDOWS_CHECKOUT} matches the working tree "
        f"({time.monotonic() - started:.1f} s)"
    )


def windows_push(name: str) -> None:
    with guest_session(name, keep=True):
        windows_deliver(name)


def windows_test(name: str, args: list[str], timeout: int) -> int:
    """Run `swift test` in the guest's checkout with the floor's compiler, for at most
    `timeout` seconds."""
    started = time.monotonic()
    swift_args = ", ".join(ps_quote(arg) for arg in args)
    result = windows_guest(
        name,
        f"""
$checkout = Join-Path $env:USERPROFILE {ps_quote(WINDOWS_CHECKOUT)}
& (Join-Path $checkout "scripts\\run-windows-tests.ps1") -RepoPath $checkout `
    -SwiftVersion {ps_quote(floor_swift_version())} -SwiftTestArgs @({swift_args})
exit $LASTEXITCODE
""",
        check=False,
        timeout=timeout,
        step=f"tests in {name}",
        hint="the guest is stopped; `--timeout <minutes>` sets the deadline",
    )
    outcome = "passed" if result.returncode == 0 else f"failed (exit {result.returncode})"
    print(f"vm: tests in {name} {outcome} ({time.monotonic() - started:.1f} s)")
    return result.returncode


@contextlib.contextmanager
def guest_session(name: str, *, keep: bool, wait_ssh: bool = True) -> Iterator[None]:
    """Start the guest, and wait for SSH unless `wait_ssh` is false. A guest this call
    started is stopped again when the block fails (a start, a timeout and a signal
    included) and, when it succeeds, unless `keep` (start, provision, push and ssh leave
    it running). A guest that was already running is never stopped. A UTM.app this run
    launched is quit afterwards by `utm_run`, unless the guest is left running."""
    started = not guest_running(name)
    succeeded = False
    try:
        windows_start(name)
        if wait_ssh:
            wait_for_ssh(name)
        yield
        succeeded = True
    finally:
        if started and not (succeeded and keep):
            with uninterruptible():
                try:
                    windows_stop(name)
                except (VMError, subprocess.CalledProcessError) as error:
                    if succeeded:
                        raise
                    print(f"vm: could not stop {name}: {error}", file=sys.stderr)
                    try:
                        running = guest_running(name)
                    except VMError:
                        running = True  # not known to have stopped
                    if running:
                        print(
                            f"vm: {name} is still running: `mise run vm:windows-stop` asks it "
                            "to shut down again, once it has finished booting; "
                            "`mise run vm:windows-stop --force` powers it off, which can "
                            "damage the disk of a Windows that is still booting",
                            file=sys.stderr,
                        )
        elif started:
            print(f"vm: {name} is running; `mise run vm:windows-stop --quit` stops it")


def windows_build_tty_example(name: str, purpose: str) -> int:
    """Build `tty-example` in the guest's checkout, in at most CONSOLE_BUILD_TIMEOUT
    seconds; its exit status."""
    built = windows_guest(
        name,
        f"""
$ErrorActionPreference = "Stop"
# Rebuild $env:Path from the registry so tools installed after sshd started resolve.
$machine = [Environment]::GetEnvironmentVariable("Path", "Machine")
$user = [Environment]::GetEnvironmentVariable("Path", "User")
$env:Path = (@($machine, $user) | Where-Object {{ $_ }}) -join ";"
Set-Location (Join-Path $env:USERPROFILE {ps_quote(WINDOWS_CHECKOUT)})
# Package.swift makes warnings errors only when this is set (mise.toml sets it on the Mac).
$env:SWIFT_TERN_SDK_WARNINGS_AS_ERRORS = "1"
& swift build --product tty-example
exit $LASTEXITCODE
""",
        check=False,
        timeout=CONSOLE_BUILD_TIMEOUT,
        step=f"building tty-example in {name} for the {purpose}",
        hint="the guest is stopped",
    )
    if built.returncode:
        print(f"vm: {purpose} in {name} failed: building tty-example exited {built.returncode}")
    return built.returncode


def judged(name: str, purpose: str, command: list[str], timeout: int, started: float) -> int:
    """Run a Mac-side judge of a guest's script, in at most `timeout` seconds."""
    process = subprocess.Popen(command)
    try:
        returncode = process.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        stop_process(process)
        raise VMError(
            timeout_message(f"the {purpose} in {name}", timeout, "the guest is stopped")
        ) from None
    except BaseException:
        stop_process(process)
        raise
    outcome = "passed" if returncode == 0 else f"failed (exit {returncode})"
    print(f"vm: {purpose} in {name} {outcome} ({time.monotonic() - started:.1f} s)")
    return returncode


def windows_console_check(name: str) -> int:
    """Build `tty-example` in the guest, then run `scripts/windows-console-check.ps1` in
    its real console, over `ssh -tt`, under `scripts/windows-console-check.py`, which
    judges what that printed. At most CONSOLE_BUILD_TIMEOUT seconds for the build and
    CONSOLE_CHECK_TIMEOUT for the check."""
    started = time.monotonic()
    if status := windows_build_tty_example(name, "console check"):
        return status
    command = [
        sys.executable,
        str(ROOT / "scripts/windows-console-check.py"),
        "--timeout",
        str(CONSOLE_CHECK_TIMEOUT - 30),
        "--",
        *ssh_args(name, "-tt"),
        "powershell",
        "-NoProfile",
        "-ExecutionPolicy",
        "Bypass",
        "-File",
        f"{WINDOWS_CHECKOUT}/scripts/windows-console-check.ps1",
    ]
    return judged(name, "console check", command, CONSOLE_CHECK_TIMEOUT, started)


def windows_tern_check(name: str) -> int:
    """Push, build `tty-example`, then run `scripts/windows-tern-check.ps1`, which runs it
    in a headless Tern (`tern serve`, driven by `tern ctl`) installed in the guest, under
    `scripts/windows-tern-check.py`, which judges what that printed. Outside the gate:
    neither CI nor `windows-check` has Tern."""
    with guest_session(name, keep=False):
        started = time.monotonic()
        windows_deliver(name)
        if status := windows_build_tty_example(name, "Tern check"):
            return status
        command = [
            sys.executable,
            str(ROOT / "scripts/windows-tern-check.py"),
            "--timeout",
            str(TERN_CHECK_TIMEOUT - 30),
            "--",
            *ssh_args(name),
            "powershell",
            "-NoProfile",
            "-ExecutionPolicy",
            "Bypass",
            "-File",
            f"{WINDOWS_CHECKOUT}/scripts/windows-tern-check.ps1",
        ]
        return judged(name, "Tern check", command, TERN_CHECK_TIMEOUT, started)


def windows_check(
    name: str, args: list[str], timeout: int, *, console_check: bool = True
) -> int:
    """Push, then test with the floor's Swift, as `linux_check` runs the tests, then, once
    they pass, check the program's console (`windows_console_check`). Tests run with
    arguments are some of the tests, and `--no-console-check` leaves the check out."""
    with guest_session(name, keep=False):
        windows_deliver(name)
        status = windows_test(name, args, timeout)
        if status:
            return status
        if args:
            print("vm: console check skipped: the tests ran with arguments")
            return 0
        if not console_check:
            print("vm: console check skipped: --no-console-check")
            return 0
        return windows_console_check(name)


# Snapshots: APFS clones of the stopped guest's Data folder (disk, firmware variables and
# TPM state). UTM's bundled qemu-img is a library, not a command, so no qcow2 snapshots.


def utm_snapshots(name: str) -> Path:
    return VM_ROOT / "utm" / name / "snapshots"


def windows_snapshot(name: str, snapshot: str | None) -> None:
    if snapshot is None:
        for path in sorted(utm_snapshots(name).glob("*")):
            print(path.name)
        return
    check_snapshot_name(snapshot)
    if guest_running(name):
        raise VMError(f"{name} is running; stop it first")
    target = utm_snapshots(name) / snapshot
    if target.exists():
        raise VMError(f"snapshot {snapshot} of {name} already exists")
    target.parent.mkdir(parents=True, exist_ok=True)
    clone_path(utm_bundle(name) / "Data", target)
    print(f"vm: {name} snapshot {snapshot} taken at {target}")


def windows_restore(name: str, snapshot: str) -> None:
    check_snapshot_name(snapshot)
    source = utm_snapshots(name) / snapshot
    if not source.is_dir():
        raise VMError(f"no snapshot {snapshot} of {name}; `vm:windows-snapshot` lists them")
    if guest_running(name):
        raise VMError(f"{name} is running; stop it first")
    data = utm_bundle(name) / "Data"
    incoming = data.with_name("Data.restoring")
    shutil.rmtree(incoming, ignore_errors=True)
    clone_path(source, incoming)
    shutil.rmtree(data)
    incoming.rename(data)
    print(f"vm: {name} restored to snapshot {snapshot}")


# Commands


def windows_status() -> None:
    """The package's guests, from files and the process table: UTM is sent nothing."""
    print(f"UTM ({UTM_DOCUMENTS}):")
    if not UTM_APP.is_dir():
        print("  UTM.app not found")
        return
    print(f"  UTM.app {'is running' if utm_app() else 'is not running'}")
    names = utm_names()
    if not names:
        print("  none")
    for name in names:
        print(f"  {'running' if guest_running(name) else 'stopped'}  {name}")


def status() -> None:
    print(f"Lima ({os.environ['LIMA_HOME']}):")
    if shutil.which("limactl") is None:
        print("  limactl not found")
    else:
        sys.stdout.flush()
        run(["limactl", "list"])
    windows_status()


def passthrough(commands: argparse._SubParsersAction, name: str) -> None:
    # No option prefix, so every argument, `-h` included, passes through to the guest.
    commands.add_parser(name, prefix_chars="\0", add_help=False).add_argument(
        "args", nargs=argparse.REMAINDER
    )


def parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="vm.py", description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("status", help="list the Lima and UTM VMs")
    for command, help_text in (
        ("linux-start", "create or start the Linux VM for this checkout"),
        ("linux-stop", "stop the Linux VM"),
        ("linux-delete", "delete the Linux VM"),
    ):
        commands.add_parser(command, help=help_text)
    check = commands.add_parser(
        "linux-check", help="run the tests in the Linux VM; swift test arguments follow --"
    )
    check.add_argument(
        "--swift",
        action="append",
        metavar="VERSION",
        help="a Swift release to test with, repeatable (default: .swift-version)",
    )
    check.add_argument("args", nargs=argparse.REMAINDER)
    passthrough(commands, "linux-ssh")
    commands.add_parser(
        "windows-grant",
        help="a person's step, once: let the app running this task control UTM (shows a prompt)",
    )
    for command, help_text in (
        ("windows-create", "add a UTM guest, a copy of a bundle"),
        ("windows-provision", "install the toolchain and the package's SSH key"),
        ("windows-start", "start the UTM guest (launching UTM.app in the background)"),
        ("windows-stop", "shut the UTM guest down"),
        ("windows-ip", "print the UTM guest's IPv4 address"),
        ("windows-push", "deliver the working tree to the guest's checkout"),
        ("windows-snapshot", "take a named snapshot of the stopped guest, or list them"),
        ("windows-restore", "put the stopped guest back to a snapshot"),
        ("windows-delete", "delete the UTM guest's bundle"),
    ):
        windows = commands.add_parser(command, help=help_text)
        windows.add_argument("--name", help="UTM guest (default: $TERN_SDK_WINDOWS_VM_NAME)")
        if command == "windows-stop":
            windows.add_argument("--force", action="store_true", help="power off")
            windows.add_argument(
                "--quit", action="store_true", help="quit UTM.app afterwards"
            )
        elif command == "windows-create":
            windows.add_argument(
                "--import", dest="bundle", type=Path, required=True, help="copy this .utm bundle"
            )
        elif command == "windows-provision":
            windows.add_argument(
                "--bootstrap-key",
                action="append",
                default=[],
                type=Path,
                metavar="PRIVATE_KEY",
                help="a key the imported guest already trusts, used until it trusts ours",
            )
        elif command == "windows-snapshot":
            windows.add_argument("snapshot", nargs="?")
        elif command == "windows-restore":
            windows.add_argument("snapshot")
    passthrough(commands, "windows-ssh")
    passthrough(commands, "windows-check")
    tern = commands.add_parser(
        "windows-tern-check",
        help="run tty-example in a headless Tern installed in the guest (outside the gate)",
    )
    tern.add_argument("--name", help="UTM guest (default: $TERN_SDK_WINDOWS_VM_NAME)")
    return parser


def guest_args(args: argparse.Namespace) -> list[str]:
    remote = getattr(args, "args", [])
    return remote[1:] if remote[:1] == ["--"] else remote


def windows_command(args: argparse.Namespace, name: str, test_timeout: int) -> int:
    """Run a command on a guest, holding its lock; a UTM.app it launched is quit after."""
    command = args.command
    with guest_lock(name, command), utm_run():
        if command == "windows-create":
            windows_create(name, args.bundle)
        elif command == "windows-provision":
            with guest_session(name, keep=True, wait_ssh=False):
                windows_provision(name, args.bootstrap_key)
        elif command == "windows-start":
            with guest_session(name, keep=True, wait_ssh=False):
                pass
        elif command == "windows-stop":
            windows_stop(name, force=args.force, quit_app=args.quit)
        elif command == "windows-push":
            windows_push(name)
        elif command == "windows-snapshot":
            windows_snapshot(name, args.snapshot)
        elif command == "windows-restore":
            windows_restore(name, args.snapshot)
        elif command == "windows-delete":
            windows_delete(name)
        elif command == "windows-tern-check":
            return windows_tern_check(name)
        elif command == "windows-ssh":
            with guest_session(name, keep=True):
                return run([*ssh_args(name), *args.args], check=False).returncode
        elif command == "windows-check":
            return windows_check(
                name, args.args, test_timeout, console_check=not args.no_console_check
            )
    return 0


def dispatch(args: argparse.Namespace) -> int:
    command = args.command
    if command == "status":
        status()
    elif command.startswith("linux-"):
        require("limactl")
        name = linux_name()
        if command == "linux-start":
            linux_start(name)
        elif command == "linux-stop":
            linux_stop(name)
        elif command == "linux-delete":
            linux_delete(name)
        elif command == "linux-ssh":
            if linux_start(name):
                print(f"vm: {name} is running; `mise run vm:linux-stop` stops it")
            return run(
                ["limactl", "shell", name, *guest_args(args)], check=False
            ).returncode
        elif command == "linux-check":
            versions = args.swift or [floor_swift_version()]
            return linux_check(name, versions, guest_args(args))
    elif command == "windows-grant":
        with utm_run():
            return windows_grant()
    elif command.startswith("windows-"):
        minutes = None
        if hasattr(args, "args"):
            args.args = guest_args(args)
            flags = ("--name", "--timeout") if command == "windows-check" else ("--name",)
            switches = ("--no-console-check",) if command == "windows-check" else ()
            options = take_leading_options(args.args, flags, switches)
            args.args = guest_args(args)
            args.name = options.get("--name")
            args.no_console_check = "--no-console-check" in options
            minutes = options.get("--timeout")
        test_timeout = test_timeout_seconds(minutes)
        name = windows_name(args)
        if command == "windows-ip":
            print(windows_ip(name))
        elif command == "windows-snapshot" and args.snapshot is None:
            windows_snapshot(name, None)
        else:
            return windows_command(args, name, test_timeout)
    return 0


def exit_on_signal(signum: int, frame: object) -> None:
    # Raise, so the `finally` blocks that stop a guest this run started still run.
    raise SystemExit(128 + signum)


def main(argv: list[str] | None = None) -> int:
    args = parser().parse_args(argv)
    storage()
    for signum in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(signum, exit_on_signal)
    try:
        return dispatch(args)
    except VMError as error:
        print(f"vm: {error}", file=sys.stderr)
        return 1
    except subprocess.CalledProcessError as error:
        print(f"vm: {failed_message(list(error.cmd), error.returncode)}", file=sys.stderr)
        return error.returncode or 1
    except KeyboardInterrupt:
        return 130


if __name__ == "__main__":
    raise SystemExit(main())
