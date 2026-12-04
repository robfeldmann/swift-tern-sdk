---
type: guide
description: The Linux guest the package's tests run in on this Mac, how Lima makes it, where it lives, how a run uses it, and how to delete it
---

# The Linux guest

`mise run vm:linux-check` runs the package's tests on Linux, and `core-example` against a scripted terminal on a pseudo-terminal, in a [Lima](https://lima-vm.io/) guest on this Mac. `scripts/vm.py` drives it; the `vm:` tasks in `mise-tasks/vm/` call that script. The guest is a place to prove the package on Linux before CI does, and it is separate from the gate: `mise run check` never starts it. The Windows guest, which UTM runs and the same script drives, has [its own guide](windows-vm.md).

Requirements: an Apple silicon Mac and `limactl` (`brew install lima`; Lima 2.0 or later).

## Tasks

| Task                                | What it does                                                                                                                                                |
| ----------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `mise run vm:linux-check`           | Runs `swift test`, then `scripts/core-example-check.py`, in the guest with the floor's Swift (`.swift-version`); exits with the status of the first to fail |
| `mise run vm:linux-check-swift-6.4` | The same with Swift 6.4, which swiftly installs in the guest on first use                                                                                   |
| `mise run vm:linux-delete`          | Deletes the guest and its disk; one that does not exist is reported, not an error                                                                           |
| `mise run vm:linux-ssh`             | Opens a shell in the guest, or runs the command after `--` there; starts the guest if it is stopped                                                         |
| `mise run vm:linux-start`           | Creates the guest on first use, then starts it                                                                                                              |
| `mise run vm:linux-stop`            | Stops the guest; one that is already stopped is reported, not an error                                                                                      |
| `mise run vm:status`                | Lists the Lima guests under `LIMA_HOME`, and the UTM guests of the Windows guide                                                                            |

Arguments after `--` reach `swift test`: `mise run vm:linux-check -- --filter FramingTests`; a run with arguments is for some of the tests, so it does not run the `core-example` check. A check starts a stopped guest and stops it again when it ends, whether the start fails, the tests fail or the run is killed with `SIGINT`, `SIGTERM` or `SIGHUP`; a guest that was already running stays running (`SIGKILL` cannot be caught, so `mise run vm:linux-stop` stops what it leaves). Like `mise run test` and `mise run test-swift-6.4`, each check prints `swift --version` and fails unless it names the major and minor of the release it was asked for, so a run cannot pass on another compiler.

## Where it lives

Lima keeps its guests under `~/.local/share/vms/lima/`, outside the repository and outside Lima's own default (`~/.lima`). `scripts/vm.py` sets `LIMA_HOME` to that folder for its own commands only, unless the variable is already set. Run `limactl` by hand with the same value to see the guest: `LIMA_HOME=~/.local/share/vms/lima limactl list`.

The guest is named `swift-tern-sdk-linux` (`TERN_SDK_LINUX_VM_NAME` picks another name, which must start with `swift-tern-sdk-`) and is defined by `scripts/config/lima/swift-tern-sdk-linux.yaml`: Ubuntu 24.04 on the host's architecture with Apple's Virtualization framework, 4 CPUs, 8 GiB of memory and a 40 GiB disk that grows as it is used. First start installs the packages a Swift toolchain needs, [swiftly](https://www.swift.org/install/linux/), and the Swift release in `.swift-version`. It needs network access and takes a few minutes. Lima runs its provision scripts on every boot, so each returns at once when its marker says the work is done: the system script when the package list is unchanged (`/var/lib/swift-tern-sdk-packages`) and the user script when the release in `.swift-version` is installed (`~/.local/state/swift-tern-sdk/swift-<release>`, which a check also writes for the releases it installs). A later start needs no network and takes seconds.

The scripts act only on instances they made: the YAML sets the parameter `Package: swift-tern-sdk`, and a command that finds an instance of that name without it refuses to edit, start, stop or delete it. A guest made before that parameter existed is refused the same way; delete it with `limactl delete` and make it again.

## The checkout and the build

A Lima guest mounts one checkout, at the same path it has on the host and writable. Each worktree has a path of its own, so one guest serves them in turn: `vm:linux-start` and `vm:linux-check` re-point a stopped guest at the checkout they run from (`limactl edit`), keeping its toolchains and caches. A running guest mounted on another checkout is refused; stop it first.

The guest never builds into the mounted `.build`. `swift test` runs with `--scratch-path ~/.cache/swift-tern-sdk/<checkout folder>-<hash of its path>/swift-<release>` on the guest's own disk, so two checkouts with one folder name do not share a build, macOS and Linux products never mix, a build is as fast as the guest's disk, and each Swift release has a folder of its own. Dependencies are cloned into that folder too. `Package.resolved` is the one file the guest writes into the checkout, and Git ignores it.

Deleting the guest, or `rm -rf ~/.cache/swift-tern-sdk` inside it, makes the next check build from nothing.

## Linux differences

- `Bundle.urls(forResourcesWithExtension:subdirectory:)` returns `[NSURL]?` on Linux and `[URL]?` on Apple platforms, with different members (`NSURL.lastPathComponent` is optional). The tests list a fixtures folder with `FileManager.contentsOfDirectory(atPath:)` instead.
- `swiftly install` exits 1 after the first install of a release it reports as installed (observed with 6.4.3 on swiftly in the guest), so `scripts/vm.py` ignores its status and lets `swiftly run` fail when a release is missing.

## Delete and rebuild

``` sh
mise run vm:linux-stop
mise run vm:linux-delete
mise run vm:linux-start
```

Deleting the guest loses nothing the repository does not hold. What the files pin: the Ubuntu image (release and digest in the YAML, which Lima checks) and swiftly (version 1.2.0, with the sha256 of its archive). What they do not: the Ubuntu packages, which apt installs at their current versions, and the Swift toolchains, which swiftly takes from swift.org by release.

## Watching the frontmost app

Run every `vm:linux-*` task through `mise run focus:watch -- <command>` when someone is using the Mac: it runs the command and exits 70 when the frontmost application changed while it ran. `scripts/frontmost-watch.swift` does the watching; it creates no window and activates nothing. The Windows guest's tasks that can start or activate UTM run through it too, and an agent starts that guest only before a milestone's review, and then at night, when nobody is using the Mac: [its guide](windows-vm.md) has the list and the rule.
