import CustomDump
import TernCore
import Testing

@testable import TernSDK

/// The probe's decision, held to the cases of the four SDKs' own tests of it: Rust's
/// `probe_follows_the_environment_and_the_tmux_option`, Go's `TestProbe`, Python's
/// `test_probe_follows_the_environment_and_the_tmux_option` and the probe's half of
/// TypeScript's `connect > TERN_TSP=0, screen and zellij skip the probe` and `connect >
/// inside tmux > probes only while Tern draws the session`. Where a port answers another
/// way than Rust, the row holds Rust's and its comment says why.
@Suite
struct ProbeTests {
  /// What tmux does when the probe asks it.
  enum Tmux: Sendable {
    /// The probe must not ask: the environment settles the answer.
    case notAsked
    /// The command succeeds and prints this.
    case prints(String)
    /// The command fails, or takes too long.
    case fails
  }

  /// One environment, tmux's behaviour, and what the probe decides and asks.
  struct Row: CustomTestStringConvertible, Sendable {
    let name: String
    let environment: [String: String]
    let tmux: Tmux
    let decision: ProgramSession.Probe?

    var testDescription: String { name }

    init(
      _ name: String, _ environment: [String: String], tmux: Tmux = .notAsked,
      decides decision: ProgramSession.Probe?
    ) {
      self.name = name
      self.environment = environment
      self.tmux = tmux
      self.decision = decision
    }
  }

  /// What a probe gave and the commands it asked tmux to run.
  struct Outcome: Equatable {
    var decision: ProgramSession.Probe?
    var asked: [[String]]
  }

  private static let inTmux = ["TMUX": "/tmp/tmux,1,0", "TMUX_PANE": "%3"]

  /// The arguments every port passes to tmux, written out so a change of them fails here.
  private static let question = ["show-options", "-qv", "@tern-tsp"]

  static let rows: [Row] = [
    // Where the environment settles the answer, tmux never runs.
    Row("no variables", [:], decides: .withDeviceAttributes),
    Row("an empty TMUX", ["TMUX": ""], decides: .withDeviceAttributes),
    // Rust, Go, Python and TypeScript read only "0" as the opt-out.
    Row("TERN_TSP other than 0", ["TERN_TSP": "1"], decides: .withDeviceAttributes),
    Row("TERN_TSP=0", ["TERN_TSP": "0"], decides: nil),
    // An empty value is unset for all four ports: Rust's `set`, Go's `!= ""`, and the
    // truthiness of Python's and TypeScript's reads.
    Row(
      "an empty STY and ZELLIJ", ["STY": "", "ZELLIJ": ""], decides: .withDeviceAttributes
    ),
    Row("TERN_TSP=0 inside tmux", inTmux.merging(["TERN_TSP": "0"]) { $1 }, decides: nil),
    Row("screen inside tmux", inTmux.merging(["STY": "1.pts"]) { $1 }, decides: nil),
    Row("zellij inside tmux", inTmux.merging(["ZELLIJ": "0"]) { $1 }, decides: nil),
    // Inside tmux without a pane, no port asks tmux.
    Row("tmux without a pane", ["TMUX": "/tmp/tmux,1,0"], decides: nil),
    Row(
      "tmux with an empty pane", ["TMUX": "/tmp/tmux,1,0", "TMUX_PANE": ""], decides: nil),
    // Inside tmux, the session's @tern-tsp option decides, and the program speaks hello
    // alone.
    Row("tmux watched", inTmux, tmux: .prints("1\n"), decides: .alone),
    Row("tmux watched without a newline", inTmux, tmux: .prints("1"), decides: .alone),
    Row("tmux unwatched", inTmux, tmux: .prints("\n"), decides: nil),
    Row("tmux with no output", inTmux, tmux: .prints(""), decides: nil),
    Row("tmux failing", inTmux, tmux: .fails, decides: nil),
    // No port's test reaches these, and the ports' trims differ: Rust trims what Unicode
    // calls White_Space, as the probe does. Go's TrimSpace and Python's strip agree on
    // NEL and no-break space but Python also trims the information separators U+001C to
    // U+001F, which Rust leaves, and TypeScript's trim leaves NEL and takes the byte
    // order mark U+FEFF, which Rust leaves.
    Row("tmux with spaces only", inTmux, tmux: .prints(" \t\r\n"), decides: nil),
    Row("tmux with a next line only", inTmux, tmux: .prints("\u{85}"), decides: nil),
    Row("tmux with a no-break space only", inTmux, tmux: .prints("\u{A0}"), decides: nil),
    Row("tmux with a separator only", inTmux, tmux: .prints("\u{1C}"), decides: .alone),
    Row(
      "tmux with a byte order mark only", inTmux, tmux: .prints("\u{FEFF}"),
      decides: .alone),
  ]

  @Test(arguments: rows)
  func `the probe follows the environment and the tmux option`(row: Row) {
    var asked: [[String]] = []
    let decision = probe(environment: row.environment) { arguments in
      asked.append(arguments)
      switch row.tmux {
      case .notAsked, .fails: return nil
      case .prints(let output): return output
      }
    }
    let expectedAsked: [[String]]
    switch row.tmux {
    case .notAsked: expectedAsked = []
    case .prints, .fails: expectedAsked = [Self.question]
    }
    expectNoDifference(
      Outcome(decision: decision, asked: asked),
      Outcome(decision: row.decision, asked: expectedAsked))
  }
}
