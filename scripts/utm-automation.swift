// Reports whether the app that runs this process may send Apple Events to UTM.app:
// `swift scripts/utm-automation.swift [--ask | --hide]`, which `scripts/vm.py` runs before it sends
// UTM anything. Without `--ask` macOS is never asked: the answer comes from the grant the
// person at the Mac already gave or refused, so nothing appears on screen. With `--ask` macOS shows its
// Automation prompt when the question was never answered; `mise run vm:windows-grant` is
// the only caller that passes it. The program sets no activation policy and opens no
// window, and UTM.app must already be running, since macOS answers only for a live target.
//
// `--hide` is the other mode: it asks macOS to hide UTM.app (`NSRunningApplication.hide()`),
// which `scripts/vm.py` does after it activated UTM.app once. It sends no Apple Event, needs
// no grant and asks nothing; exit status 0 hidden, 12 UTM.app is not running, 13 macOS
// declined, 64 bad argument.
//
// Exit status of the check: 0 granted; 10 refused (the person denied it, or must switch it on in System
// Settings); 11 never answered and not asked; 12 UTM.app is not running; 13 any other
// OSStatus, printed to standard error; 64 for a bad argument. The numbers start at 10 so
// that the `swift` driver's own status 1, when it cannot compile this file, is none of them.
// scripts/vm.py holds the same numbers.

import AppKit
import ApplicationServices
import Foundation

let granted: Int32 = 0
let refused: Int32 = 10
let unanswered: Int32 = 11
let notRunning: Int32 = 12
let failed: Int32 = 13

let bundleIdentifier = "com.utmapp.UTM"

let options = Array(CommandLine.arguments.dropFirst())
guard options.isEmpty || options == ["--ask"] || options == ["--hide"] else {
    FileHandle.standardError.write(Data("usage: utm-automation [--ask | --hide]\n".utf8))
    exit(64)
}
let ask = options == ["--ask"]

if options == ["--hide"] {
    let running = NSRunningApplication.runningApplications(
        withBundleIdentifier: bundleIdentifier)
    guard let application = running.first else { exit(notRunning) }
    exit(application.hide() ? granted : failed)
}

let target = NSAppleEventDescriptor(bundleIdentifier: bundleIdentifier)
guard let descriptor = target.aeDesc else {
    FileHandle.standardError.write(Data("no descriptor for \(bundleIdentifier)\n".utf8))
    exit(failed)
}

let status = AEDeterminePermissionToAutomateTarget(
    descriptor, typeWildCard, typeWildCard, ask)
switch status {
case noErr: exit(granted)
case OSStatus(errAEEventNotPermitted): exit(refused)
case OSStatus(errAEEventWouldRequireUserConsent): exit(unanswered)
case OSStatus(procNotFound): exit(notRunning)
default:
    FileHandle.standardError.write(Data("OSStatus \(status)\n".utf8))
    exit(failed)
}
