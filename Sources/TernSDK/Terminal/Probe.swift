import TernCore

/// The question the probe asks tmux: the arguments of the `tmux` command, joined by single
/// spaces.
let tmuxWatchQuestion = "show-options -qv @tern-tsp"

/// Whether and how the environment lets a session speak to Tern, as the reference's
/// detection rules give it: never with `TERN_TSP=0`, nor inside screen (`STY`) or zellij
/// (`ZELLIJ`), which swallow the protocol's strings; outside tmux, `hello` with DA1; inside
/// tmux (`TMUX` set), only while Tern draws the tmux session, which it shows by setting the
/// session's `@tern-tsp` option, and then `hello` alone, since tmux answers DA1 itself. A
/// variable counts as set when it is not empty.
///
/// `tmux` runs a `tmux` command for the probe: its argument is the command's arguments
/// joined by single spaces, and it gives the command's standard output, nil when the
/// command fails or takes too long. The probe asks only inside tmux, with the question
/// ``tmuxWatchQuestion``, and does not ask when the environment already settles the answer.
///
/// The result holds no pane: inside tmux a session that probes reads `TMUX_PANE` for the
/// pane whose title updates it turns off, which the probe has found not empty.
///
/// - Returns: nil when the session must not probe.
func probe(
  environment: [String: String], tmux: (String) -> String?
) -> ProgramSession.Probe? {
  func isSet(_ name: String) -> Bool {
    environment[name].map { !$0.isEmpty } ?? false
  }
  if environment["TERN_TSP"] == "0" || isSet("STY") || isSet("ZELLIJ") {
    return nil
  }
  guard isSet("TMUX") else {
    return .withDeviceAttributes
  }
  guard isSet("TMUX_PANE"), let watched = tmux(tmuxWatchQuestion) else {
    return nil
  }
  return watched.unicodeScalars.allSatisfy { $0.properties.isWhitespace }
    ? nil : .alone
}
