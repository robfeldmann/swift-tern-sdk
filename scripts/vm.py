#!/usr/bin/env python3
"""The package's VMs: the Linux guest under Lima and the Windows guest under UTM.

docs/guides/vms.md and docs/guides/windows-vm.md are the guides. Disks live under
~/.local/share/vms/<manager>/: LIMA_HOME overrides that, and it is set for this process and
its children only, so other Lima users on the host keep their own default. The Linux guest
mounts the checkout this script runs from and builds into a folder of its own, never the
checkout's `.build`. The Windows guest is a UTM bundle in UTM's own container (`utmctl` and
the bundle's config.plist are the sources of truth for it), reached by SSH with a key and a
generated config under ~/.config/swift-tern-sdk/; a push delivers the working tree to a
checkout of its own in the guest.

Commands are `<guest kind>-<action>`; `dispatch` routes on the kind, so another guest kind
adds its own section and its own branch there.
"""

from __future__ import annotations

import argparse
import base64
import contextlib
import html
import json
import os
import plistlib
import re
import secrets
import shlex
import shutil
import signal
import socket
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HOME = Path.home()
VM_ROOT = HOME / ".local/share/vms"

LINUX_CONFIG = ROOT / "scripts/config/lima/swift-tern-sdk-linux.yaml"
LINUX_DEFAULT_NAME = "swift-tern-sdk-linux"

CONFIG_DIR = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config") / "swift-tern-sdk"
SSH_CONFIG = CONFIG_DIR / "vm-ssh.config"
KNOWN_HOSTS = CONFIG_DIR / "vm-known-hosts"
SSH_KEY = CONFIG_DIR / "vm-key"

# UTM. `utmctl` drives UTM.app over Apple Events and launches it when it is not running,
# but `start` and `stop` hang for two minutes with OSStatus -1712 unless UTM.app has been
# activated once since it launched, and a launch by `utmctl`, `open -g` or the URL scheme
# never is. The code below activates UTM itself and avoids Apple Events where a file
# answers the question.
UTM_BUNDLE_ID = "com.utmapp.UTM"
UTM_APP = Path("/Applications/UTM.app")
UTMCTL = shutil.which("utmctl") or str(UTM_APP / "Contents/MacOS/utmctl")
UTM_DOCUMENTS = HOME / "Library/Containers/com.utmapp.UTM/Data/Documents"
DHCPD_LEASES = Path("/var/db/dhcpd_leases")
UTM_TIMEOUT = 180
BOOT_TIMEOUT = 600

WINDOWS_DEFAULT_NAME = "swift-tern-sdk-windows-11"
WINDOWS_PREFIX = "swift-tern-sdk-"
WINDOWS_USER = "tester"
WINDOWS_CHECKOUT = "swift-tern-sdk"
WINDOWS_TEMP = "C:/Windows/Temp"
WINDOWS_PROVISION_SCRIPT = ROOT / "scripts/provision-windows-vm.ps1"
WINDOWS_TEST_SCRIPT = ROOT / "scripts/run-windows-tests.ps1"


class VMError(Exception):
    """A failure the user can act on; printed without a traceback."""


def run(args: list[str], *, check: bool = True, capture: bool = False, **kwargs):
    try:
        return subprocess.run(
            args, check=check, capture_output=capture, text=capture, **kwargs
        )
    except FileNotFoundError:
        raise VMError(f"required command is missing: {args[0]}") from None


def output(args: list[str]) -> str:
    return run(args, capture=True).stdout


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


def utm_app() -> str | None:
    """`None` when UTM.app is not running, else "hidden" or "visible"."""
    # The first line reads `"UTM" ASN:0x0-0x61c61c: (hidden)` while a launch nothing
    # activated runs, or one the user hid; an activated UTM has no state.
    header = output(["lsappinfo", "info", UTM_BUNDLE_ID]).splitlines()[:1]
    if not header or "ASN:" not in header[0] or "[ NULL ]" in header[0]:
        return None
    return "hidden" if "(hidden)" in header[0] else "visible"


def frontmost_bundle_id() -> str | None:
    asn = output(["lsappinfo", "front"]).strip()
    info = output(["lsappinfo", "info", "-only", "bundleid", asn]) if asn else ""
    match = re.search(r'bundleID="([^"]+)"', info)
    return match.group(1) if match else None


def utmctl(*args: str, check: bool = True, capture: bool = True):
    """Run `utmctl`; a failure carries what it printed."""
    result = run([UTMCTL, *args], check=False, capture=capture)
    if check and result.returncode:
        error = ((result.stderr or "") + (result.stdout or "")).strip()
        raise VMError(f"utmctl {' '.join(args)} failed (exit {result.returncode}): {error}")
    return result


def utm_ensure_running() -> None:
    """Launch or activate UTM.app, then hand focus back to the caller's app.

    `open -a` is what activates UTM; `utmctl start` and `stop` hang without it. The
    activation takes focus for about a second, and `open -b` gives it back.
    """
    if not UTM_APP.is_dir():
        raise VMError("UTM.app is not installed: run `brew install --cask utm`")
    if utm_app() == "visible":
        return
    front = frontmost_bundle_id()
    run(["open", "-a", str(UTM_APP)])
    deadline = time.monotonic() + 30
    while utmctl("list", check=False).returncode != 0:
        if time.monotonic() > deadline:
            raise VMError("UTM.app did not answer `utmctl list` within 30 s")
        time.sleep(0.5)
    if front and front != UTM_BUNDLE_ID:
        run(["open", "-b", front], check=False)


def utm_quit() -> None:
    if utm_app() is None:
        return
    run(["osascript", "-e", f'tell application id "{UTM_BUNDLE_ID}" to quit'])
    deadline = time.monotonic() + 30
    while utm_app() is not None:
        if time.monotonic() > deadline:
            raise VMError("UTM.app did not quit within 30 s")
        time.sleep(0.5)
    print("vm: UTM.app quit")


def utm_state(name: str) -> str:
    """`utmctl status`, or "stopped" from the bundle alone while UTM.app is not running."""
    utm_bundle(name)
    if utm_app() is None:
        return "stopped"
    return utmctl("status", name).stdout.strip()


def utm_wait(name: str, state: str, timeout: int = UTM_TIMEOUT) -> None:
    deadline = time.monotonic() + timeout
    while utm_state(name) != state:
        if time.monotonic() > deadline:
            raise VMError(f"{name} did not reach {state} within {timeout} s")
        time.sleep(2)


def utm_busy(besides: str | None = None) -> list[str]:
    """The guests in UTM's folder, other than `besides`, that are not stopped. Only
    `utmctl status` is asked of them: whoever's they are, a task never changes them."""
    if utm_app() is None:
        return []
    return [
        name
        for name in utm_bundles()
        if name != besides and utmctl("status", name).stdout.strip() != "stopped"
    ]


def utm_quit_when_alone(name: str) -> None:
    """Quit UTM.app unless a guest that is not `name` runs in it: that one is not ours."""
    busy = utm_busy(name)
    if busy:
        print(f"vm: UTM.app stays open: {', '.join(busy)} is not stopped")
    else:
        utm_quit()


def windows_name(args: argparse.Namespace) -> str:
    """`--name`, then $TERN_SDK_WINDOWS_VM_NAME, then the one `swift-tern-sdk-*` guest."""
    name = getattr(args, "name", None)
    remote = getattr(args, "args", None)
    # Pass-through commands take no options; a leading `--name <vm>` is still honored.
    if remote and remote[:1] == ["--name"] and len(remote) > 1:
        name = remote[1]
        del remote[:2]
    name = name or os.environ.get("TERN_SDK_WINDOWS_VM_NAME")
    if not name and args.command != "windows-create":
        names = utm_names()
        name = names[0] if len(names) == 1 and WINDOWS_DEFAULT_NAME not in names else None
    name = name or WINDOWS_DEFAULT_NAME
    # No variable or argument may point a task at a guest this package did not make.
    if not name.startswith(WINDOWS_PREFIX) or "/" in name:
        raise VMError(f"{name!r} is not a guest of this package: its name starts with {WINDOWS_PREFIX}")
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
            ]
        )
        print(f"vm: generated {SSH_KEY}")


def forget_host_key(name: str) -> None:
    if KNOWN_HOSTS.exists():
        run(
            ["ssh-keygen", "-q", "-R", name, "-f", str(KNOWN_HOSTS)],
            capture=True,
            check=False,
        )
        Path(f"{KNOWN_HOSTS}.old").unlink(missing_ok=True)


def write_ssh_config(extra_keys: list[Path] | None = None) -> None:
    """Write a Host entry for every guest of the package; the key is ours, plus `extra_keys`."""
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
        connect = f'exec /usr/bin/nc "$({resolve})" 22'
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


def ssh_answers(name: str) -> bool:
    options = ["-o", "ConnectTimeout=10", "-o", "BatchMode=yes"]
    return run([*ssh_args(name, *options), "exit 0"], check=False).returncode == 0


def wait_for_ssh(name: str) -> None:
    """Wait until the guest's SSH server accepts a key."""
    deadline = time.monotonic() + BOOT_TIMEOUT
    while True:
        attempt = run(
            [*ssh_args(name, "-o", "ConnectTimeout=10", "-o", "BatchMode=yes"), "exit 0"],
            check=False,
            capture=True,
        )
        if attempt.returncode == 0:
            return
        if time.monotonic() > deadline:
            raise VMError(
                f"{name} did not accept SSH within {BOOT_TIMEOUT} s: {attempt.stderr.strip()}"
            )
        time.sleep(5)


def port_open(host: str, port: int) -> bool:
    with socket.socket() as probe:
        probe.settimeout(3)
        try:
            probe.connect((host, port))
        except OSError:
            return False
    return True


def wait_for_port(name: str, port: int, timeout: int) -> bool:
    """Wait for the guest to listen on `port`; false when it does not within `timeout`."""
    deadline = time.monotonic() + timeout
    while True:
        try:
            if port_open(windows_ip(name), port):
                return True
        except VMError:
            pass  # no lease yet: the guest is still booting
        if time.monotonic() > deadline:
            return False
        time.sleep(3)


def windows_ip(name: str) -> str:
    """The guest's IPv4 address: UTM guest tools first, then the host's DHCP lease."""
    if utm_app() is not None and utm_state(name) == "started":
        result = utmctl("ip-address", name, check=False)
        for line in result.stdout.splitlines():
            if re.fullmatch(r"\d+\.\d+\.\d+\.\d+", line.strip()):
                return line.strip()
    mac = utm_config(name)["Network"][0]["MacAddress"]
    wanted = [int(octet, 16) for octet in mac.split(":")]
    # Entries look like `hw_address=1,76:f9:a1:50:3c:f0`, octets without zero padding.
    leases = DHCPD_LEASES.read_text(encoding="utf-8") if DHCPD_LEASES.exists() else ""
    address = None
    for block in leases.split("}"):
        fields = dict(
            line.strip().split("=", 1) for line in block.splitlines() if "=" in line
        )
        hardware = fields.get("hw_address", "").partition(",")[2]
        if hardware and [int(octet, 16) for octet in hardware.split(":")] == wanted:
            address = fields["ip_address"]  # the last entry is the newest
    if address is None:
        raise VMError(
            f"no address for {name} ({mac}): it has not booted on this host yet, "
            "or its lease in /var/db/dhcpd_leases expired"
        )
    return address


# Start, stop, create and delete


def windows_start(name: str) -> None:
    utm_ensure_running()
    if utm_state(name) != "started":
        # No `--hide`: it prints OSStatus -10004 twice per command (UTM issue 5509).
        result = utmctl("start", name, check=False)
        if result.returncode != 0:
            error = (result.stderr or result.stdout).strip()
            if "-1712" in error:
                error += (
                    "; UTM.app was never activated since it launched, so Apple Events "
                    "time out: quit it (`mise run vm:windows-stop --quit`) and retry"
                )
            raise VMError(f"utmctl start {name} failed: {error}")
        utm_wait(name, "started")
    write_ssh_config()
    print(f"vm: {name} is started")


def windows_stop(name: str, *, force: bool = False, quit_app: bool = False) -> None:
    if utm_state(name) != "stopped":
        utm_ensure_running()
        if force:
            # `utmctl stop` defaults to this power-off event.
            utmctl("stop", name, "--force")
        elif ssh_answers(name):
            # Windows ignores the ACPI request now and then; `shutdown` never does.
            run([*ssh_args(name), "shutdown /s /f /t 0"], check=False)
        else:
            utmctl("stop", name, "--request")
        utm_wait(name, "stopped")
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
    if utm_app() is not None:
        # UTM scans its documents folder when it launches: a running UTM would not see
        # the new bundle. A running guest, whoever's, is never stopped for that.
        if utm_busy():
            raise VMError("a UTM guest is not stopped; stop it first, UTM.app has to be quit")
        utm_quit()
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
    if utm_state(name) != "stopped":
        raise VMError(f"{name} is not stopped; stop it first")
    if utm_app() is not None:
        # UTM lists its bundles from memory; the next launch scans the folder again.
        utm_quit_when_alone(name)
        if utm_app() is not None:
            raise VMError("UTM.app has a guest running, and it must be quit to delete a bundle")
    shutil.rmtree(bundle)
    forget_host_key(name)
    write_ssh_config()
    print(f"vm: deleted {name}")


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


def windows_run(name: str, *command: str, check: bool = True):
    """Run a command in the guest over SSH, relaying stderr through the decoder."""
    process = subprocess.Popen([*ssh_args(name), *command], stderr=subprocess.PIPE)
    relay = threading.Thread(target=relay_powershell_stderr, args=(process.stderr,))
    relay.start()
    returncode = process.wait()
    relay.join()
    if check and returncode:
        raise subprocess.CalledProcessError(returncode, process.args)
    return subprocess.CompletedProcess(process.args, returncode)


def windows_guest(name: str, script: str, *, check: bool = True):
    """Run a PowerShell script in the guest, streaming its output."""
    return windows_run(name, *powershell(script), check=check)


def windows_reboot(name: str) -> None:
    run([*ssh_args(name), "shutdown /r /t 0"], check=False)
    address = windows_ip(name)
    deadline = time.monotonic() + UTM_TIMEOUT
    while port_open(address, 22):
        if time.monotonic() > deadline:
            raise VMError(f"{name} did not go down for its reboot within {UTM_TIMEOUT} s")
        time.sleep(3)
    wait_for_ssh(name)


def windows_provision(name: str, bootstrap_keys: list[Path]) -> None:
    """Converge the guest on the Swift release `.swift-version` names; reboots as needed."""
    # A guest imported from a bundle trusts the keys its source did, not ours yet: they
    # let the first run in, and the provisioning script authorizes our own key.
    write_ssh_config(bootstrap_keys)
    swift_version = floor_swift_version()
    if not ssh_answers(name):
        if not wait_for_port(name, 22, UTM_TIMEOUT):
            raise VMError(
                f"{name} has no SSH server yet. In the guest, open an elevated PowerShell "
                "and run\n"
                "  Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0; "
                "Set-Service sshd -StartupType Automatic; Start-Service sshd\n"
                f"then rerun `mise run vm:windows-provision`; it asks for {WINDOWS_USER}'s "
                "password once and installs its key."
            )
        print(f"vm: {name} asks for a password until its key is installed")
    script = f"{WINDOWS_TEMP}/{WINDOWS_PROVISION_SCRIPT.name}"
    key = f"{WINDOWS_TEMP}/{SSH_KEY.name}.pub"
    run(
        [
            "scp",
            "-q",
            "-F",
            str(SSH_CONFIG),
            str(WINDOWS_PROVISION_SCRIPT),
            str(SSH_KEY.with_suffix(".pub")),
            f"{name}:{WINDOWS_TEMP}/",
        ]
    )
    command = (
        f"powershell -NoProfile -ExecutionPolicy Bypass -File {script} "
        f"-ExpectedSwiftVersion {swift_version} -AuthorizedKeyPath {key}"
    )
    for attempt in range(1, 6):
        print(f"vm: provisioning {name} (pass {attempt})")
        result = windows_run(name, command, check=False)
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
        run(["scp", "-q", "-F", str(SSH_CONFIG), str(archive), f"{name}:{remote}"])
    # The checkout is a Git repository whose index records the last delivery, so paths
    # the host no longer has are removed, and ignored paths (`.build`) stay.
    windows_guest(
        name,
        f"""
$ErrorActionPreference = "Stop"
$archive = {ps_quote(remote)}
$checkout = Join-Path $env:USERPROFILE {ps_quote(WINDOWS_CHECKOUT)}
New-Item -ItemType Directory -Force $checkout | Out-Null
Set-Location $checkout
if (-not (Test-Path .git)) {{ git init -q }}
$delivered = [Collections.Generic.HashSet[string]]::new([string[]]@(tar -tzf $archive))
foreach ($path in @(git -c core.quotePath=false ls-files)) {{
    if (-not $delivered.Contains($path)) {{
        Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    }}
}}
tar -xzf $archive
if ($LASTEXITCODE) {{ throw "tar failed with exit code $LASTEXITCODE" }}
# The index only records deliveries; never let Git rewrite line endings on the way in.
git -c core.autocrlf=false add -A
Remove-Item $archive -Force
""",
    )
    print(
        f"vm: {name}:~/{WINDOWS_CHECKOUT} matches the working tree "
        f"({time.monotonic() - started:.1f} s)"
    )


def windows_push(name: str) -> None:
    with guest_session(name, keep=True):
        windows_deliver(name)


def windows_test(name: str, args: list[str]) -> int:
    """Run `swift test` in the guest's checkout with the floor's compiler."""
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
    )
    outcome = "passed" if result.returncode == 0 else f"failed (exit {result.returncode})"
    print(f"vm: tests in {name} {outcome} ({time.monotonic() - started:.1f} s)")
    return result.returncode


@contextlib.contextmanager
def guest_session(name: str, *, keep: bool, wait_ssh: bool = True):
    """Start the guest, and wait for SSH unless `wait_ssh` is false. A guest this call
    started is stopped again, with UTM.app when this call launched it, when the block
    fails (a start included) and after SIGTERM or SIGHUP (`main` turns them into
    SystemExit); when it succeeds only unless `keep` (start, provision, push and ssh
    leave it running). A guest that was already started is never stopped."""
    launched = utm_app() is None
    started = utm_state(name) != "started"
    try:
        windows_start(name)
        if wait_ssh:
            wait_for_ssh(name)
        yield
    except BaseException:
        if started:
            # A second signal must not cut the cleanup short.
            for number in (signal.SIGTERM, signal.SIGHUP):
                signal.signal(number, signal.SIG_IGN)
            try:
                windows_stop(name, quit_app=launched)
            except (VMError, subprocess.CalledProcessError) as error:
                print(f"vm: could not stop {name}: {error}", file=sys.stderr)
        raise
    else:
        if started and not keep:
            windows_stop(name, quit_app=launched)
        elif started:
            print(f"vm: {name} is running; `mise run vm:windows-stop --quit` stops it")


def windows_check(name: str, args: list[str]) -> int:
    """Push, then test with the floor's Swift, as `linux_check` runs the tests."""
    with guest_session(name, keep=False):
        windows_deliver(name)
        return windows_test(name, args)


# Snapshots: APFS clones of the stopped guest's Data folder (disk, firmware variables and
# TPM state). UTM's bundled qemu-img is a library, not a command, so no qcow2 snapshots.


def utm_snapshots(name: str) -> Path:
    return VM_ROOT / "utm" / name / "snapshots"


def windows_snapshot(name: str, snapshot: str | None) -> None:
    if snapshot is None:
        for path in sorted(utm_snapshots(name).glob("*")):
            print(path.name)
        return
    if utm_state(name) != "stopped":
        raise VMError(f"{name} is not stopped; stop it first")
    target = utm_snapshots(name) / snapshot
    if target.exists():
        raise VMError(f"snapshot {snapshot} of {name} already exists")
    target.parent.mkdir(parents=True, exist_ok=True)
    clone_path(utm_bundle(name) / "Data", target)
    print(f"vm: {name} snapshot {snapshot} taken at {target}")


def windows_restore(name: str, snapshot: str) -> None:
    source = utm_snapshots(name) / snapshot
    if not source.is_dir():
        raise VMError(f"no snapshot {snapshot} of {name}; `vm:windows-snapshot` lists them")
    if utm_state(name) != "stopped":
        raise VMError(f"{name} is not stopped; stop it first")
    data = utm_bundle(name) / "Data"
    incoming = data.with_name("Data.restoring")
    shutil.rmtree(incoming, ignore_errors=True)
    clone_path(source, incoming)
    shutil.rmtree(data)
    incoming.rename(data)
    print(f"vm: {name} restored to snapshot {snapshot}")


# Commands


def windows_status() -> None:
    print(f"UTM ({UTM_DOCUMENTS}):")
    if not UTM_APP.is_dir():
        print("  UTM.app not found")
        return
    names = utm_names()
    if not names:
        print("  none")
    for name in names:
        # `utmctl list` would launch UTM.app; the bundles answer without it.
        note = "  (UTM.app not running)" if utm_app() is None else ""
        print(f"  {utm_state(name)}  {name}{note}")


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
    for command, help_text in (
        ("windows-create", "add a UTM guest, a copy of a bundle"),
        ("windows-provision", "install the toolchain and the package's SSH key"),
        ("windows-start", "start the UTM guest (launching UTM.app if needed)"),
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
    return parser


def guest_args(args: argparse.Namespace) -> list[str]:
    remote = getattr(args, "args", [])
    return remote[1:] if remote[:1] == ["--"] else remote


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
    elif command.startswith("windows-"):
        if hasattr(args, "args"):
            args.args = guest_args(args)
        name = windows_name(args)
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
        elif command == "windows-ip":
            print(windows_ip(name))
        elif command == "windows-push":
            windows_push(name)
        elif command == "windows-snapshot":
            windows_snapshot(name, args.snapshot)
        elif command == "windows-restore":
            windows_restore(name, args.snapshot)
        elif command == "windows-delete":
            windows_delete(name)
        elif command == "windows-ssh":
            with guest_session(name, keep=True):
                return run([*ssh_args(name), *args.args], check=False).returncode
        elif command == "windows-check":
            return windows_check(name, args.args)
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
        return error.returncode or 1
    except KeyboardInterrupt:
        return 130


if __name__ == "__main__":
    raise SystemExit(main())
