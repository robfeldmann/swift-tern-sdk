#!/usr/bin/env python3
"""The package's VMs: the Linux guest under Lima.

docs/guides/vms.md is the guide. Disks live under ~/.local/share/vms/<manager>/: LIMA_HOME
overrides that, and it is set for this process and its children only, so other Lima users on
the host keep their own default. The guest mounts the checkout this script runs from and
builds into a folder of its own, never the checkout's `.build`.

Commands are `<guest kind>-<action>`; `dispatch` routes on the kind, so another guest kind
adds its own section and its own branch there.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HOME = Path.home()
VM_ROOT = HOME / ".local/share/vms"

LINUX_CONFIG = ROOT / "scripts/config/lima/swift-tern-sdk-linux.yaml"
LINUX_DEFAULT_NAME = "swift-tern-sdk-linux"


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


def linux_name() -> str:
    return os.environ.get("TERN_SDK_LINUX_VM_NAME") or LINUX_DEFAULT_NAME


def floor_swift_version() -> str:
    return (ROOT / ".swift-version").read_text(encoding="utf-8").strip()


def lima_vm(name: str) -> dict | None:
    # Read the whole list: stopping early used to close the pipe while limactl wrote.
    listing = output(["limactl", "list", "--json"])
    entries = [json.loads(line) for line in listing.splitlines() if line.strip()]
    return next((entry for entry in entries if entry["name"] == name), None)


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
    vm = lima_vm(name)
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


def linux_stop(name: str) -> None:
    """Stop the VM; one that is stopped or does not exist is reported, not an error."""
    vm = lima_vm(name)
    if vm is None:
        print(f"vm: {name} does not exist")
    elif vm["status"] != "Running":
        print(f"vm: {name} is already stopped ({vm['status']})")
    else:
        run(["limactl", "stop", name])


def linux_delete(name: str) -> None:
    """Delete the VM; one that does not exist is reported, not an error."""
    if lima_vm(name) is None:
        print(f"vm: {name} does not exist")
    else:
        run(["limactl", "delete", name])


# Run for one Swift release: install it when the guest lacks it, print its version, then
# test into a build folder on the guest's own disk, one per checkout and release, never
# the mount's `.build`. `swiftly install` of a release it holds only says so, and it exits
# 1 after the first install of a release it reports as installed, so the status is not
# read here: a release that is missing fails at `swiftly run`.
LINUX_TEST_SCRIPT = r"""
set -euo pipefail
repo_root="$1"
swift_version="$2"
scratch="$HOME/.cache/swift-tern-sdk/$(basename "$repo_root")/swift-$swift_version"
shift 2

source ~/.local/share/swiftly/env.sh

swiftly install "$swift_version" --assume-yes || true
cd "$repo_root"
# As mise-tasks/test and mise-tasks/test-swift-6.4 do: a run whose compiler is not the
# release's major and minor passes tests it has not earned.
want="$(cut -d. -f1,2 <<<"$swift_version")"
version="$(swiftly run swift --version "+$swift_version" 2>&1)"
echo "$version"
if ! grep -Eq "Swift version ${want//./\\.}\." <<<"$version"; then
  echo "error: this run needs Swift ${want}, but swiftly's \`swift\` is not it" >&2
  exit 1
fi
swiftly run swift test --scratch-path "$scratch" "$@" "+$swift_version"
"""


def linux_check(name: str, versions: list[str], args: list[str]) -> int:
    """Run the tests in the guest once per Swift release; the first failing status wins."""
    started = linux_start(name)
    status = 0
    try:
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
        if started:
            run(["limactl", "stop", name])
    return status


# Commands


def status() -> None:
    print(f"Lima ({os.environ['LIMA_HOME']}):")
    if shutil.which("limactl") is None:
        print("  limactl not found")
        return
    sys.stdout.flush()
    run(["limactl", "list"])


def passthrough(commands: argparse._SubParsersAction, name: str) -> None:
    # No option prefix, so every argument, `-h` included, passes through to the guest.
    commands.add_parser(name, prefix_chars="\0", add_help=False).add_argument(
        "args", nargs=argparse.REMAINDER
    )


def parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="vm.py", description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("status", help="list the Lima VMs")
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
    return 0


def main(argv: list[str] | None = None) -> int:
    args = parser().parse_args(argv)
    storage()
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
