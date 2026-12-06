import ExampleSupport
import Foundation
import TernSDK

// The plain path alone: the page, stacked, as text. The loop that runs it in Tern is
// another row's.
let environment = ProcessInfo.processInfo.environment
let dashboard = Dashboard(
  clock: ExampleClock(environment: environment),
  random: ExampleRandom(environment: environment))
let width = Int(environment["COLUMNS"] ?? "") ?? 100
// swiftlint:disable:next no_print
print(plain(dashboard.main(stacked: true), columns: width), terminator: "")
