---
type: guide
description: The Windows 11 ARM64 guest the package's tests run in on this Mac, how UTM holds it, how to add and provision it, how a run uses it, and how to snapshot, stop and delete it
---

# The Windows guest

`mise run vm:windows-check` runs the package's tests on Windows, in a [UTM](https://mac.getutm.app/) guest on this Mac. `scripts/vm.py` drives it with `utmctl` and SSH; the `vm:windows-*` tasks in `mise-tasks/vm/` call that script. The guest is a place to prove the package on Windows before CI does, and it is separate from the gate: `mise run check` never starts it. [The Linux guest](vms.md) is its sibling and shares the script.

Requirements: an Apple silicon Mac, UTM in `/Applications/UTM.app` and a UTM bundle (`*.utm`) of a Windows 11 ARM64 guest to copy. The guest needs tens of GB of free disk space on an APFS volume; the copy is an APFS clone, so it shares blocks with its source until the two diverge.

## Tasks

| Task                            | What it does                                                                                                    |
| ------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| `mise run vm:windows-create`    | Adds a guest to UTM: `--import <bundle.utm>` copies a bundle under a name that starts with `swift-tern-sdk-`    |
| `mise run vm:windows-provision` | Converges the guest on the toolchain the checkout names, OpenSSH with the package's key and the UTM guest tools |
| `mise run vm:windows-check`     | Delivers the working tree, runs `swift test` in the guest with the floor's Swift and exits with its status      |
| `mise run vm:windows-push`      | Delivers the working tree to the guest's checkout                                                               |
| `mise run vm:windows-ssh`       | Opens a shell in the guest, or runs the command after `--` there                                                |
| `mise run vm:windows-start`     | Starts the guest, launching UTM.app when it is not running                                                      |
| `mise run vm:windows-stop`      | Shuts the guest down; `--force` powers it off and `--quit` quits UTM.app afterwards                             |
| `mise run vm:windows-ip`        | Prints the guest's IPv4 address                                                                                 |
| `mise run vm:windows-snapshot`  | Clones the stopped guest's data under a name, or lists the snapshots                                            |
| `mise run vm:windows-restore`   | Puts the stopped guest back to a snapshot                                                                       |
| `mise run vm:windows-delete`    | Deletes the stopped guest's bundle                                                                              |
| `mise run vm:status`            | Lists the Lima guests and the UTM guests of this package                                                        |

Every task except `vm:windows-ssh` and `vm:windows-check` takes `--name <guest>`; those two take everything after the task name to the guest, but a leading `--name <guest>` is still honored. Arguments after `--` reach `swift test`: `mise run vm:windows-check -- --filter FramingTests`.

A guest is picked in this order: `--name`, `TERN_SDK_WINDOWS_VM_NAME`, `swift-tern-sdk-windows-11`, or the one `swift-tern-sdk-*` bundle when exactly one exists. A name that does not start with `swift-tern-sdk-` is refused by every task, so no argument or variable can point a task at a guest this package did not make, and `vm:status` lists only guests with that prefix.

## Add the guest

``` sh
mise run vm:windows-create --import <bundle.utm>
mise run vm:windows-provision --bootstrap-key <private key the source guest trusts>
mise run vm:windows-stop
mise run vm:windows-snapshot provisioned
```

`windows-create` copies the bundle into UTM's documents folder (`~/Library/Containers/com.utmapp.UTM/Data/Documents/`) as `swift-tern-sdk-windows-11.utm` with a fresh UUID and MAC address, so the copy and its source can run side by side. UTM finds bundles only when it launches, so `windows-create` quits UTM first when no guest is running and refuses to continue when one is.

The imported guest trusts the keys its source did. `windows-provision` takes one of them, repeatable, as `--bootstrap-key`, uses it until the guest trusts the package's own key (`~/.config/swift-tern-sdk/vm-key`, generated on first use), and the provisioning script then authorizes that key. A guest with no SSH server yet makes the task stop and print the one command to run in an administrator PowerShell in the guest.

## Provision

The script, `scripts/provision-windows-vm.ps1`, converges the guest on the toolchain the checkout names. Every step checks before it installs, so provisioning is idempotent and a run with nothing to do changes nothing:

- OpenSSH Server, with the firewall rule and the package's key in `C:\ProgramData\ssh\administrators_authorized_keys`.
- `PasswordNeverExpires` for the account, Developer Mode so symlinks need no elevation, and Git.
- Visual Studio 2022 Community with the Desktop C++ workload and the Windows 11 SDK.
- The Swift toolchain `.swift-version` names (the swift.org ARM64 installer).
- The UTM guest tools, from an ISO the script mounts in the guest.

Visual Studio usually leaves a reboot pending. Over SSH the script then exits with code 100, and `vm.py` reboots the guest and runs it again, up to five passes. The guest's log is `C:\ProgramData\SwiftTernSdk\Provision\provision-windows-vm.log`.

## Check

`vm:windows-check` starts a stopped guest, waits for SSH, delivers the working tree and runs `scripts/run-windows-tests.ps1`, which prints `swift --version`, fails unless it names the major and minor of `.swift-version`, and runs `swift test` with the arguments after `--`. Like `mise run test`, it cannot pass on another compiler. A guest the task started is stopped again when it ends, also when it fails or is killed with SIGTERM or SIGHUP, and UTM.app with it when the task launched it; a guest that was already started stays started.

The tree is delivered as the files `git ls-files --cached --others --exclude-standard` lists, in a tar.gz over `scp`, into `swift-tern-sdk` in the guest user's home folder. That checkout is a Git index of the last delivery, so files removed on the host disappear in the guest, while ignored paths such as `.build` stay and keep builds incremental. Edits made in the guest are overwritten by the next delivery. `vm:windows-push` delivers and leaves the guest running when it started it.

## SSH and IP

``` sh
mise run vm:windows-ip
mise run vm:windows-ssh
mise run vm:windows-ssh -- swift --version
```

`vm:windows-ip` asks `utmctl ip-address` while UTM runs and the guest is started (this needs the guest tools), and otherwise reads the guest's lease from `/var/db/dhcpd_leases` by the MAC address in the bundle's `config.plist`.

The tasks write `~/.config/swift-tern-sdk/vm-ssh.config` with a `Host <guest>` entry for each guest of the package. The entry's `ProxyCommand` resolves the address through `vm.py windows-ip` on every connection, so plain `ssh` and `scp` work without knowing it: `ssh -F ~/.config/swift-tern-sdk/vm-ssh.config swift-tern-sdk-windows-11`. Nothing edits `~/.ssh/config`. Host keys are recorded per guest in `~/.config/swift-tern-sdk/vm-known-hosts`.

## Start and stop

`vm:windows-start` launches UTM.app when needed and activates it once, which brings its window forward for about a second and hands focus back to the app that was frontmost. UTM answers Apple Events only after it has been activated once since it launched, and no other launch (`utmctl`, `open -g`, the `utm://` URL scheme) activates it, so the task never uses one. It returns when `utmctl status` says `started`.

`vm:windows-stop` asks the guest to shut down over SSH, and over UTM when SSH does not answer; `--force` powers it off. `--quit` quits UTM.app afterwards, unless another guest is running. End a session with `vm:windows-stop --quit` so nothing keeps running between sessions.

## Snapshots

A snapshot clones the stopped guest's `Data/` folder (disk, firmware variables and TPM state) to `~/.local/share/vms/utm/<guest>/snapshots/<name>/` with an APFS clone, so it is instant and shares its blocks until the guest diverges. UTM's bundled `qemu-img` is a library, not a command, so qcow2-internal snapshots are not used. `vm:windows-snapshot <name>` takes one, with no name it lists them, and `vm:windows-restore <name>` puts the guest back to one. Both refuse to run while the guest is started. A snapshot is never overwritten: after provisioning again with a new toolchain, take a new one under a new name.

## Watching the frontmost app

Run `vm:windows-start`, `vm:windows-check`, `vm:windows-push` and `vm:windows-ssh` through `mise run focus:watch -- <command>`: they start UTM.app, whose activation is the focus change the watcher reports (exit 70).

## Troubleshooting

### macOS asks whether to let an app control UTM, or `utmctl` reports `Virtual machine not found`

`utmctl` talks to UTM through Apple Events, which macOS gates with an Automation grant for the responsible app, the app whose process tree runs the task, not the terminal tab. Without the grant macOS shows a prompt, and until it is answered every `utmctl` call fails (`-1743`, or a missing guest, or a timeout). Approve the app once under System Settings, Privacy and Security, Automation, then run the task again.

### `utmctl start` hangs for two minutes and fails with `OSStatus -1712`

UTM was launched by something that never activated it. Run `mise run vm:windows-stop --quit` and retry; do not launch UTM with `open -g` before the tasks.

### SSH refuses the password after a few weeks

Windows expires local passwords after 42 days, after which sshd rejects the password. `windows-provision` sets `PasswordNeverExpires`, but a guest that aged before that needs one console sign-in in UTM to set a new password, then `mise run vm:windows-provision` once more.

### `windows-stop` does not stop the guest

Windows now and then ignores UTM's ACPI shutdown request, which is why `windows-stop` runs `shutdown /s /f /t 0` over SSH when SSH answers. If the guest is wedged, use `mise run vm:windows-stop --force`.

### UTM does not show the new bundle

UTM scans its documents folder only when it launches. `windows-create` quits UTM for that reason; a bundle copied there by hand needs UTM quit and reopened.

### `no address for <guest>`

The guest has not booted on this host yet, or its DHCP lease expired and UTM is quit. Start it with `mise run vm:windows-start`.
