import Foundation
import TernSDK

/// What the build does, one step at a time.
let steps = ["Resolving", "Fetching", "Compiling", "Linking", "Testing", "Packaging"]

/// How long each step takes.
let stepDuration = Duration.milliseconds(450)

/// The text a log line ends with once its step is done: `ok` in green, then a newline.
let stepDone = " \u{1B}[32mok\u{1B}[0m\r\n"

/// `[####----] 50%` for a fraction clamped to 0...1, and `[--------]` when it is unknown,
/// `width` cells wide.
func bar(_ value: Double?, width: Int = 20) -> String {
  guard let value else {
    return "[\(String(repeating: "-", count: width))]"
  }
  let fraction = min(1, max(0, value))
  let fill = Int((fraction * Double(width)).rounded())
  let filled = String(repeating: "#", count: fill)
  let empty = String(repeating: "-", count: width - fill)
  return "[\(filled)\(empty)] \(Int((fraction * 100).rounded()))%"
}

/// The hour, minute and second of `date` in UTC, as `12:00:01`.
func clockTime(_ date: Date) -> String {
  let seconds = Int(date.timeIntervalSince1970.rounded(.down))
  let ofDay = ((seconds % 86_400) + 86_400) % 86_400
  func two(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }
  return "\(two(ofDay / 3_600)):\(two(ofDay / 60 % 60)):\(two(ofDay % 60))"
}

/// The log line of `step` as it starts at `now`: a dimmed time stamp, then the step.
func logLine(_ step: String, at now: Date) -> String {
  "\u{1B}[2m\(clockTime(now))\u{1B}[0m \(step)..."
}

/// The milliseconds from `started` to `now`.
func milliseconds(from started: Date, to now: Date) -> Int {
  Int((now.timeIntervalSince(started) * 1_000).rounded())
}

/// `Done in 2.7s` for `took` milliseconds, to a tenth of a second as JavaScript's
/// `(took / 1000).toFixed(1)` gives it: the tenth nearest the double's exact value. Only a
/// multiple of 50 ms that is not of 100 is a tie in decimal, and there the double
/// `took / 1000` lies above, on or below the tie: `x * 1000 - took`, which one fused
/// multiply-add gives exactly, says which, and the tenth rounds up unless it is below. A
/// negative `took`, from a clock that stepped back, gets a minus sign and the digits of its
/// magnitude, as `toFixed` writes it, `-0.0` for -40 ms included.
func doneLine(took: Int) -> String {
  let sign = took < 0 ? "-" : ""
  let took = abs(took)
  var tenths = took / 100
  let rest = took % 100
  if rest > 50 {
    tenths += 1
  } else if rest == 50 {
    let seconds = Double(took) / 1_000
    if (-Double(took)).addingProduct(seconds, 1_000) >= 0 {
      tenths += 1
    }
  }
  return "Done in \(sign)\(tenths / 10).\(tenths % 10)s"
}

/// The build's card with `done` steps finished: running while `took` is nil, done once it
/// holds the milliseconds the build took. `log` is the output so far, with escapes.
func buildPage(done: Int, took: Int?, log: String) -> Page<Never> {
  Page(
    main: Col {
      Card("Building tern-sdk") {
        Row(spacing: .md) {
          if took == nil {
            Spinner(
              steps.indices.contains(done) ? steps[done] : "Finishing", style: .dots
            )
            .id("spin")
          } else {
            Text("Finished").id("spin")
          }
          if let took {
            Elapsed(stopped: took).id("time")
          } else {
            Elapsed(age: 0).id("time")
          }
        }
        .id("now")
        Ansi(log).id("log")
        ProgressView(Double(done) / Double(steps.count), label: "\(done)/\(steps.count)")
          .id("bar")
      }
      .status(took == nil ? .running : .done)
      .tone(took == nil ? .accent : .success)
      .id("build")
    })
}
