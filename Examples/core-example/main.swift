import TernWire

#if os(macOS) || os(Linux)
  import Foundation

  if isatty(0) == 1, isatty(1) == 1, let mode = RawMode.enter() {
    let shell = Shell(
      hello: HelloQuery(versions: [1], app: "core-example"), write: writeToStandardOutput)
    let drew = await shell.run(reading: standardInputStream())
    mode.restore()
    if !drew {
      printPlainLine("count: 0")
    }
  } else {
    printPlainLine("count: 0")
  }
  exit(0)
#else
  // swiftlint:disable:next no_print
  print("core-example needs a POSIX terminal.")
#endif
