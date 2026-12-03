// Runs a command and fails when the frontmost application changes while it runs:
// `swift scripts/frontmost-watch.swift <command> [argument…]`, which `mise run focus:watch`
// wraps. It polls `NSWorkspace.shared.frontmostApplication` every tenth of a second on a run
// loop, from before the command starts until it ends, and creates no window and activates
// nothing. Each change is written to standard error as it is seen, naming the application
// that became frontmost, its executable's path and the time since the command started.
//
// A pass rules out a change of the frontmost application lasting a tenth of a second or
// more, and nothing else: a window that becomes key without its application activating, or
// an activation shorter than one poll, can still take a person's keyboard focus.
//
// The command runs in the watcher's process group, as it would unwrapped, so it reads the
// terminal and takes the terminal's Ctrl-C and hangup itself. An interrupt, termination or
// hangup a process sends is passed on to the command once more, since it may have been sent
// to the watcher alone; one the terminal sends is not, since the command has it already. A
// process that signals the whole group may therefore reach the command twice.
// The watcher waits for the command to end.
//
// Exit status: 70 when the frontmost application changed; otherwise the command's status,
// or 128 plus the signal's number when a signal ended it; 64 for no command, 127 when it
// cannot be started.
//
// With `FOCUS_WATCH_FAKE_FRONTMOST` set to a file, the frontmost application is read from
// that file's first line instead, so the failure can be shown without taking anyone's
// focus: a command that writes another path to the file is reported as a change.

import AppKit
import Darwin
import Foundation

/// The status for a change of the frontmost application, apart from any a command uses.
let focusChangedStatus: Int32 = 70

let arguments = Array(CommandLine.arguments.dropFirst())
guard !arguments.isEmpty else {
  FileHandle.standardError.write(Data("usage: frontmost-watch <command> [argument…]\n".utf8))
  exit(64)
}

/// The frontmost application, as its name and executable's path.
func frontmost() -> String {
  if let fake = ProcessInfo.processInfo.environment["FOCUS_WATCH_FAKE_FRONTMOST"] {
    let text = (try? String(contentsOfFile: fake, encoding: .utf8)) ?? ""
    return text.split(separator: "\n").first.map(String.init) ?? "none"
  }
  guard let app = NSWorkspace.shared.frontmostApplication else {
    return "none"
  }
  let name = app.localizedName ?? "?"
  return "\(name) (\(app.executableURL?.path ?? "?"), pid \(app.processIdentifier))"
}

func report(_ line: String) {
  FileHandle.standardError.write(Data("frontmost-watch: \(line)\n".utf8))
}

let first = frontmost()
var current = first
var changed = false

// Spawned in the watcher's own process group (no `POSIX_SPAWN_SETPGROUP`), with its
// environment, standard streams and the `PATH` lookup of `posix_spawnp`.
var argv: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) } + [nil]
var child: pid_t = 0
let spawned = posix_spawnp(&child, arguments[0], nil, nil, &argv, environ)
for pointer in argv {
  free(pointer)
}
guard spawned == 0 else {
  report("\(arguments[0]): \(String(cString: strerror(spawned)))")
  exit(127)
}
let start = Date()

// A signal a process sent (`si_pid` not 0) may have reached the watcher alone, so it goes on
// to the command; one the terminal sent, a Ctrl-C or a hangup, reached the whole foreground
// group, the command with it, and goes no further. Either way the watcher keeps sampling
// until the command ends.
var forward = sigaction()
forward.__sigaction_u.__sa_sigaction = { number, info, _ in
  if let info, info.pointee.si_pid != 0 {
    kill(child, number)
  }
}
forward.sa_flags = SA_SIGINFO | SA_RESTART
sigemptyset(&forward.sa_mask)
for number in [SIGINT, SIGTERM, SIGHUP] {
  sigaction(number, &forward, nil)
}

func sample() {
  let app = frontmost()
  guard app != current else {
    return
  }
  if !changed {
    report("the frontmost application changed while the command ran; at the start: \(first)")
  }
  changed = true
  current = app
  report(String(format: "%6.1f s: ", Date().timeIntervalSince(start)) + app)
}

var status: Int32 = 0
while true {
  sample()
  let ended = waitpid(child, &status, WNOHANG)
  if ended == child || (ended == -1 && errno != EINTR) {
    break
  }
  RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
}
sample()

if changed {
  exit(focusChangedStatus)
}
// The wait status: the low seven bits are the signal that ended the command, if one did,
// and the next eight its exit status.
let signalNumber = status & 0x7f
exit(signalNumber == 0 ? (status >> 8) & 0xff : 128 + signalNumber)
