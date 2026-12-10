---
type: guide
description: The Windows 11 ARM64 guest the package's tests run in on this Mac, how UTM holds it, how to add and provision it, how a run uses it, and how to snapshot, stop and delete it
---

# The Windows guest

`mise run vm:windows-check` runs the package's tests on Windows, in a [UTM](https://mac.getutm.app/) guest on this Mac. `scripts/vm.py` drives it with `utmctl` and SSH; the `vm:windows-*` tasks in `mise-tasks/vm/` call that script. The guest is a place to prove the package on Windows before CI does, and it is separate from the gate: `mise run check` never starts it. [The Linux guest](vms.md) is its sibling and shares the script.

## When the guest starts

A coding agent (see `AGENTS.md`) starts the Windows guest only before a milestone's review, and then at night, when nobody is using the Mac. Between milestones CI alone proves Windows. Starting UTM can take the focus from whatever app a person is using, so a start takes it as little as UTM allows, leaves UTM in front or a prompt on screen only when the output says so, and nothing starts UTM by accident: every task that can start or activate UTM runs through `mise run focus:watch -- <command>`, and an agent never retries a start, whatever it printed.

Requirements: an Apple silicon Mac, UTM in `/Applications/UTM.app` and a UTM bundle (`*.utm`) of a Windows 11 ARM64 guest to copy. The guest needs tens of GB of free disk space on an APFS volume; the copy is an APFS clone, so it shares blocks with its source until the two diverge.

## Tasks

| Task                             | What it does                                                                                                               |
| -------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `mise run vm:windows-create`     | Adds a guest to UTM: `--import <bundle.utm>` copies a bundle under a name that starts with `swift-tern-sdk-`               |
| `mise run vm:windows-provision`  | Converges the guest on the toolchain the checkout names, OpenSSH with the package's key and the UTM guest tools            |
| `mise run vm:windows-check`      | Delivers the working tree, runs `swift test` in the guest with the floor's Swift, then checks `tty-example` in its console |
| `mise run vm:windows-tern-check` | Delivers the working tree, builds `tty-example` and runs it in a headless Tern installed in the guest; outside the gate    |
| `mise run vm:windows-push`       | Delivers the working tree to the guest's checkout                                                                          |
| `mise run vm:windows-ssh`        | Opens a shell in the guest, or runs the command after `--` there                                                           |
| `mise run vm:windows-start`      | Starts the guest, launching UTM.app in the background when it is not running                                               |
| `mise run vm:windows-stop`       | Shuts the guest down; `--force` powers it off and `--quit` quits UTM.app afterwards                                        |
| `mise run vm:windows-grant`      | A person's step, once: lets the app that runs the tasks control UTM; an agent never runs it                                |
| `mise run vm:windows-ip`         | Prints the guest's IPv4 address                                                                                            |
| `mise run vm:windows-snapshot`   | Clones the stopped guest's data under a name, or lists the snapshots                                                       |
| `mise run vm:windows-restore`    | Puts the stopped guest back to a snapshot                                                                                  |
| `mise run vm:windows-delete`     | Deletes the stopped guest's bundle                                                                                         |
| `mise run vm:status`             | Lists the Lima guests and the UTM guests of this package; sends UTM nothing                                                |

Every task except `vm:windows-grant` takes `--name <guest>`. `vm:windows-ssh` and `vm:windows-check` take everything else to the guest, after any leading `--name <guest>` and, for `vm:windows-check`, `--timeout <minutes>` and `--no-console-check`. Arguments after `--` reach `swift test`: `mise run vm:windows-check -- --filter FramingTests`.

Run through `mise run focus:watch --`: `vm:windows-start`, `vm:windows-stop`, `vm:windows-provision`, `vm:windows-push`, `vm:windows-check`, `vm:windows-tern-check` and `vm:windows-ssh`, each of which may launch UTM.app, send it Apple Events or quit it. Never through it, because it is meant to show a prompt: `vm:windows-grant`. Send UTM nothing, and need no watcher: `vm:status`, `vm:windows-ip`, `vm:windows-snapshot`, `vm:windows-restore`, `vm:windows-create` and `vm:windows-delete`; the last two refuse while UTM.app is open that they did not launch, so quit it first.

A guest is picked in this order: `--name`, `TERN_SDK_WINDOWS_VM_NAME`, `swift-tern-sdk-windows-11`, or the one `swift-tern-sdk-*` bundle when exactly one exists. A name that does not start with `swift-tern-sdk-` is refused by every task, so no argument or variable can point a task at a guest this package did not make, and `vm:status` lists only guests with that prefix.

## Add the guest

``` sh
mise run vm:windows-create --import <bundle.utm>
mise run vm:windows-provision --bootstrap-key <private key the source guest trusts>
mise run vm:windows-stop
mise run vm:windows-snapshot provisioned
```

`windows-create` copies the bundle into UTM's documents folder (`~/Library/Containers/com.utmapp.UTM/Data/Documents/`) as `swift-tern-sdk-windows-11.utm` with a fresh UUID and MAC address, so the copy and its source can run side by side. UTM finds bundles only when it launches, so `windows-create` stops while UTM.app is open: quit it by hand, then run the task. `windows-delete` leaves the guest's snapshots under `~/.local/share/vms/utm/<guest>/snapshots/` and says so; remove them by hand.

The imported guest trusts the keys its source did. `windows-provision` takes one of them, repeatable, as `--bootstrap-key`, uses it until the guest trusts the package's own key (`~/.config/swift-tern-sdk/vm-key`, generated on first use), and the provisioning script then authorizes that key. A guest that was just started has no DHCP lease and no SSH server for a while, so the first probe of the key rarely succeeds. The task then waits up to 10 minutes for port 22 to open (probed with `/usr/bin/nc -z`) and asks for the key again for a minute while sshd finishes starting; a guest that trusts a bootstrap key goes on with it and never asks for a password. Only a guest whose port 22 answers and refuses every key makes the task say that it asks for a password. A recorded host key that differs from the guest's stops the task at once (see Troubleshooting). A guest whose port 22 stays closed for the 10 minutes makes the task stop and say whether it got an address and that nothing listened; it may still be booting (run the task again) or have no SSH server, for which the message prints the one command to run in an administrator PowerShell in the guest.

## Provision

The script, `scripts/provision-windows-vm.ps1`, converges the guest on the toolchain the checkout names. Every step checks before it installs, so provisioning is idempotent and a run with nothing to do changes nothing:

- OpenSSH Server, with the firewall rule and the package's key in `C:\ProgramData\ssh\administrators_authorized_keys`.
- `PasswordNeverExpires` for the account, Developer Mode so symlinks need no elevation, and Git.
- Visual Studio 2022 Community with the Desktop C++ workload and the Windows 11 SDK.
- The Swift toolchain `.swift-version` names (the swift.org ARM64 installer).
- The UTM guest tools, from an ISO the script mounts in the guest.

Nothing the script downloads is trusted by its address alone. `scripts/config/windows-vm.json` pins each download (Git, Swift, the UTM guest tools, Visual Studio's bootstrapper) to an https address and a SHA-256, and `vm.py` delivers that file with the script, which checks the hash before it runs anything. Each entry says in `pinnedBy` how its address is held still: a versioned address, or, for Visual Studio, whose address moves, a content-addressed one that is also checked for Microsoft's Authenticode signature. A `.swift-version` with no pin makes `vm:windows-provision` stop before it changes anything in the guest.

Visual Studio usually leaves a reboot pending. Over SSH the script then exits with code 100, and `vm.py` reboots the guest and runs it again, up to five passes. The guest's log is `C:\ProgramData\SwiftTernSdk\Provision\provision-windows-vm.log`.

## Check

`vm:windows-check` starts a stopped guest, waits for SSH, delivers the working tree and runs `scripts/run-windows-tests.ps1`, which prints `swift --version`, fails unless it names the major and minor of `.swift-version`, and runs `swift test` with the arguments after `--`. Like `mise run test`, it cannot pass on another compiler. When the tests pass, and ran without arguments, it builds `tty-example` in the guest and runs the console check below; `--no-console-check` leaves that out. A guest the task started is stopped again when it ends, also when it fails, times out or is killed with SIGINT, SIGTERM or SIGHUP, and UTM.app with it when the task launched it; a guest that was already started stays started.

The console check is two scripts. `scripts/windows-console-check.ps1` runs in the guest, through `ssh -tt`, which makes Windows' OpenSSH server give the session a ConPTY. It prints three marked lines. `TERN-CONSOLE-BEFORE` holds the console's input and output modes and code pages and the modes of the process's standard input and output handles (`none` for one that is not a console's), the handles the program inherits as its file descriptors 0 and 1. Then it runs `tty-example.exe` attached to that console with nothing redirected, with the variables `Session.connect` reads cleared and with `TERN_TSP_RECORD` set to a temporary file. `TERN-CONSOLE-AFTER` holds the same, the program's exit code and its milliseconds; `TERN-CONSOLE-RECORD` holds the first 8 KiB of the program's recording in base64, and the script removes the file. `scripts/windows-console-check.py` on the Mac runs that `ssh` on a pseudo-terminal of its own, answers the host's queries (`ESC [ 6 n` and DA1) and judges what arrived. It passes when all three marked lines arrived, both standard handles were consoles before and after, the modes and code pages are the same before and after, the program and the command exited 0, the recording holds the `hello` the program sent, and the program printed the counter as plain text in under 5080 ms: the `hello` reply's second, the undecided input's 30 ms in `ProgramSession`, the 50 ms the terminal driver reads for after a handshake with no answer, and four seconds, a guess nothing measured, to start a program in a virtual machine. The standard handles and the recording are what show the program's console code ran: the recorder opens only once the program has opened the terminal, and writes the `hello` first, so a program whose standard handles were not consoles, and that so never reached its console code, fails with a reason of its own. If the `hello` APC string does reach the Mac, the host passes output through, and the script goes on as Tern does through a ConPTY (the OSC 877 reply the moment the `hello` is seen, the DA1 answer when the program's DA1 arrives, the surface's open message, `q`, the close) with no time limit. The summary of what the host did is always printed, with one line for each host query it holds that is none of the four it knows (`ESC [ 6 n`, DA1, `ESC [ ? 9001 h`, `ESC [ ? 1004 h`) and so is not answered, and a failure prints the transcript with its bytes escaped. `mise run test-scripts` tests the judgement against a fake guest; the check against the real guest has the deadlines of 10 minutes for the build and 5 minutes for the run.

To run the Mac-side script alone against a guest, which saves the tests, build the program in the guest first (the script never builds it), then run the check, from the checkout:

``` sh
mise run vm:windows-start
mise run vm:windows-push
mise run vm:windows-ssh -- swift build --product tty-example --package-path swift-tern-sdk
scripts/windows-console-check.py -- ssh -tt -F ~/.config/swift-tern-sdk/vm-ssh.config swift-tern-sdk-windows-11 powershell -NoProfile -ExecutionPolicy Bypass -File swift-tern-sdk/scripts/windows-console-check.ps1
mise run vm:windows-stop
```

`scripts/windows-console-check.py --help` prints the same.

### In Tern

`vm:windows-tern-check` runs `tty-example` in Tern itself, in a guest where Tern is installed and on the `Path` (`tern.exe`, `tern.com`, its `conpty.dll` and `OpenConsole.exe`); nothing provisions it, so the task is outside the gate and CI. It starts a stopped guest, delivers the working tree, builds `tty-example` and runs `scripts/windows-tern-check.ps1` over plain `ssh`, under `scripts/windows-tern-check.py`, which judges what it printed; a guest it started is stopped after.

The guest's script starts `tern serve --control 0 --out <folder>` with `TERN_CONFIG_DIR`, `TERN_DAEMON_SOCKET` and `STENCIL_LOG_DIR` in a temporary folder of its own, so it reads no other Tern's state and asks for no sign-in, and with `STENCIL_GPU=cpu`: the guest has no GPU driver, and Tern then takes two to three minutes to listen. It reads the port `serve` prints on its standard output (`{"control":{"host":"127.0.0.1","port":N}}`) and drives it with `tern ctl --control N`. A Unix socket path, which `tern help dev` also allows, never listened in the guest. `serve` runs in the SSH session, in session 0 with no desktop, and needs nothing from the logged-in session.

In Tern's pane, whose shell is Windows PowerShell, it runs with `tern ctl run` a batch file of its own (`run` takes one word): first itself as a hello probe, which writes the SDK's `hello` query and DA1 from a console in raw mode and keeps what the console's input then gives; then `scripts/windows-console-check.ps1` around `tty-example` with `-Report` and `-Record` files, which hold the marked lines and the program's recording. While the program runs, it reads `tern ctl tree` until the counter shows 0, sends `tern ctl key +`, reads the tree until the counter shows 1, takes `tern ctl dump`, and sends `tern ctl key q`. Each `tern ctl` call has a time limit. However the steps end, it then stops `serve`, ends what is left of two kinds: the processes descended from `serve`, as listed while it still ran (each known by its process ID and creation time, and ended only if both still match), and any process whose command line names the run's folder. A process the run caused that is neither, one started detached by a process that had already exited, is not caught. Then it removes the folder; a path with a space is refused before the folder exists. Only then does it report, with what it had to end and whether the folder is gone.

The check passes when the hello probe read the reply to `hello` as OSC 877 (`ESC ] 877 ; tsp ; r ; …`), as the reference's transport page says Tern answers through a ConPTY, and no APC string; when the recording holds the `hello` the program sent, the reply that arrived, the surface it opened and the close it sent; when the tree showed the counter at 0, then at 1 after the key; when the program exited 0 with the console's modes and code pages after as before; and when nothing the run started was left for the script to end and the folder was removed. The Mac-side script prints each of these with its evidence.

The test run has a deadline of 30 minutes, CI's limit for its Windows job; `--timeout <minutes>` changes it. Every other step has a limit of its own (each `utmctl` call, each SSH and `scp` step, the guest's boot, a delivery, a provisioning pass), and a step that outruns it fails naming itself. Only one task works on a guest at a time: a second waits, printing which command holds the guest, and fails after 40 minutes.

The tree is delivered as the files `git ls-files --cached --others --exclude-standard` lists, in a tar.gz over `scp`, into `swift-tern-sdk` in the guest user's home folder. That checkout is a Git index of the last delivery, so files removed on the host disappear in the guest, while ignored paths such as `.build` stay and keep builds incremental. Edits made in the guest are overwritten by the next delivery. `vm:windows-push` delivers and leaves the guest running when it started it.

## SSH and IP

``` sh
mise run vm:windows-ip
mise run vm:windows-ssh
mise run vm:windows-ssh -- swift --version
```

`vm:windows-ip` reads the guest's lease from `/var/db/dhcpd_leases` by the MAC address in the bundle's `config.plist`, and sends UTM nothing. When the file holds several leases for the address, the one that expires last wins.

The tasks write `~/.config/swift-tern-sdk/vm-ssh.config` with a `Host <guest>` entry for each guest of the package. The entry's `ProxyCommand` resolves the address through `vm.py windows-ip` of the checkout that wrote the file last, on every connection, so plain `ssh` and `scp` work without knowing it: `ssh -F ~/.config/swift-tern-sdk/vm-ssh.config swift-tern-sdk-windows-11`. A task run from another checkout writes the file again. Nothing edits `~/.ssh/config`. Host keys are recorded per guest in `~/.config/swift-tern-sdk/vm-known-hosts`.

## Start and stop

UTM answers Apple Events only from an app macOS lets control it, and a start must not take the focus from the app a person is using, so `vm:windows-start` goes in this order:

1. UTM.app, when it is not running, is launched in the background (`open -g`); nothing activates it. The task waits up to 30 seconds for macOS to list it as running, which takes a fraction of a second, and remembers the process it first sees. A UTM.app that is already running is used as it is.
2. Before any Apple Event, a small Swift program, `scripts/utm-automation.swift`, asks macOS whether the app that runs the task holds the Automation grant for UTM, **without** letting macOS prompt. With no grant the task stops, quits the UTM.app it launched with SIGTERM (no Apple Event), and names the app to grant and the one command a person runs: `mise run vm:windows-grant`.
3. With the grant, `utmctl list` is tried for 30 seconds. Only when UTM.app stays silent is it activated once. In a `finally`, focus is handed back to the app that had it (when one did), and UTM.app is hidden, through the same Swift program (`--hide`, which sends no Apple Event). The output says that UTM.app was activated, whether focus was handed back, and whether it is hidden.
4. The guest is addressed by the UUID in its bundle's `config.plist`, never by a display name another registered guest could share, and started with `utmctl start --hide`. The task returns when the guest's disk is held open.

`--hide` hides UTM.app's main window; `utmctl` has no option for the guest's own display window, so whether one opens is unproven until the guest runs.

Whatever happens, the UTM.app the run launched, a launch that was interrupted included, is quit when the run ends, unless a guest runs in it, and the output says what was left running when it could not be quit. It is quit with SIGTERM to the process the run saw, and with no Apple Event, unless the grant is held. Only that process counts: a UTM.app that was already open, or one that has replaced the run's own, is never signalled, and the output says that the one now running is not the one the run launched.

`vm:windows-stop` asks the guest to shut down over SSH, and over UTM when SSH does not answer; `--force` powers it off. `--quit` quits UTM.app afterwards, unless another guest is running, and says so only when UTM.app quit. A UTM.app the task did not launch is quit by Apple Event, which needs the grant; without it the task stops and says that UTM.app is open and may not be quit.

## The Automation grant

macOS decides once whether an app may control UTM, per app: the one whose process tree runs the task, not the terminal tab. A person runs `mise run vm:windows-grant` once from that app. It launches UTM.app in the background, shows macOS's prompt on purpose, and quits UTM.app again. An agent never runs it, and a task that finds no grant fails instead of asking. If macOS was told no before, the task prints what to do: switch the app on under UTM in System Settings, Privacy and Security, Automation, or run `tccutil reset AppleEvents`, which makes every app ask again, and run the task once more.

## Snapshots

A snapshot clones the stopped guest's `Data/` folder (disk, firmware variables and TPM state) to `~/.local/share/vms/utm/<guest>/snapshots/<name>/` with an APFS clone, so it is instant and shares its blocks until the guest diverges. UTM's bundled `qemu-img` is a library, not a command, so qcow2-internal snapshots are not used. `vm:windows-snapshot <name>` takes one, with no name it lists them, and `vm:windows-restore <name>` puts the guest back to one. Both refuse to run while the guest is started. A snapshot is never overwritten: after provisioning again with a new toolchain, take a new one under a new name.

## Troubleshooting

### The task says an app has no Automation grant for UTM

The app that runs the tasks may not control UTM yet, or macOS was told no. A person runs `mise run vm:windows-grant` once; the task's message names the app. An agent never runs it and never retries the start.

### `utmctl list` does not answer, or fails with `OSStatus -1712`

UTM.app did not answer the Apple Event in time. The task activated it once, which brings its window forward for a moment, and said so. If it still fails, a person opens UTM.app by hand once; an agent does not retry.

### The guest did not open port 22

`windows-provision` waited 10 minutes and the message says whether the guest got an address (a DHCP lease for its MAC address). Without an address, check in UTM's window that Windows has started. With an address and nothing listening, sign in at the console and run `Get-Service sshd`; if it is missing, run the command the message prints. If the guest was only slow, run the task again, which waits again.

### The host key recorded for the guest differs

A task stops with `the host key recorded for <guest> … differs from the one it offers` when ssh refuses with `Host key verification failed`: `~/.config/swift-tern-sdk/vm-known-hosts` holds a key under the guest's name that the machine at its address does not offer. It is not a missing SSH server and not a password, so the task does not wait. The record may be of another machine, or the guest may have been reinstalled. If the guest is the one you meant, forget the record with the command the message prints, `ssh-keygen -R <guest> -f ~/.config/swift-tern-sdk/vm-known-hosts`, and run the task again; the task never forgets a key by itself.

### The task could not stop the guest it started

A task that fails after starting a stopped guest asks it to shut down. A Windows that is still booting can ignore that, and the task then says `is still running` and names the two ways to stop it. `mise run vm:windows-stop` asks again, and works once Windows has finished booting. `mise run vm:windows-stop --force` powers the guest off at once, which can damage the disk of a Windows that is still booting, so it is the last resort; the task never does it by itself.

### SSH refuses the password after a few weeks

Windows expires local passwords after 42 days, after which sshd rejects the password. `windows-provision` sets `PasswordNeverExpires`, but a guest that aged before that needs one console sign-in in UTM to set a new password, then `mise run vm:windows-provision` once more.

### `windows-stop` does not stop the guest

Windows now and then ignores UTM's ACPI shutdown request, which is why `windows-stop` runs `shutdown /s /f /t 0` over SSH when SSH answers. If the guest is wedged, use `mise run vm:windows-stop --force`.

### UTM does not show the new bundle

UTM scans its documents folder only when it launches. `windows-create` refuses while UTM.app is open for that reason; a bundle copied there by hand needs UTM quit and reopened.

### `no address for <guest>`

The guest has not booted on this host yet, or its DHCP lease in `/var/db/dhcpd_leases` expired. Start it with `mise run vm:windows-start`.
