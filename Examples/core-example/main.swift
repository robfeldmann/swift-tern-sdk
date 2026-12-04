import TernWire

#if os(macOS) || os(Linux)
  import Foundation

  if isatty(0) == 1, isatty(1) == 1, let mode = RawMode.enter() {
    let shell = Shell(
      hello: HelloQuery(versions: [1], app: "core-example"), write: writeToStandardOutput)
    let outcome = await shell.run(reading: standardInputStream())
    mode.restore()
    if !outcome.drew {
      printPlainLine("count: 0")
    }
    exit(outcome.failed ? 1 : 0)
  } else {
    printPlainLine("count: 0")
  }
#else
  // swiftlint:disable:next no_print
  print("core-example needs a POSIX terminal.")
#endif
