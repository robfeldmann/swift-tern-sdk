public import TernWire

/// What a terminal can do, as its `hello` reply says and its events keep current.
public struct TerminalCapabilities: Equatable, Sendable {
  /// The terminal's name (`term`).
  public var terminal: String?
  /// The terminal's version (`ver`).
  public var terminalVersion: String?
  /// The kinds it draws; nil when the reply did not say, which the TypeScript SDK's
  /// session reads as every kind (see ``draws(_:)``). An empty set names none.
  public var kinds: Set<Kind>?  // swiftlint:disable:this discouraged_optional_collection
  /// The features it has.
  public var features: Set<TerminalFeature>
  /// The most bytes a message's body may hold before it is chunked (`apc`).
  public var bodyLimit: Int
  /// How many frames of a listening surface may wait for an acknowledgement.
  public var credits: Int
  /// The pane's width in cells, when known.
  public var columns: Int?
  /// A cell's size in pixels, when known.
  public var cell: CellSize?
  /// Whether the theme is dark; nil until the reply or a `theme` event says.
  public var dark: Bool?  // swiftlint:disable:this discouraged_optional_boolean
  /// Whether the user asked for reduced motion.
  public var reduceMotion: Bool
  /// Whether times are shown on a 12-hour clock.
  public var hour12: Bool

  /// The capabilities a `hello` reply gives: `apc` and `credits` default to the
  /// protocol's, the flags to false, the rest to unknown.
  public init(_ reply: HelloReply) {
    terminal = reply.terminal
    terminalVersion = reply.terminalVersion
    kinds = reply.kinds.map(Set.init)
    features = Set(reply.features)
    bodyLimit = reply.bodyLimit ?? TSPProtocol.defaultBodyLimit
    credits = reply.credits ?? TSPProtocol.defaultCredits
    columns = reply.columns
    cell = reply.cell
    dark = reply.dark
    reduceMotion = reply.reduceMotion ?? false
    hour12 = reply.hour12 ?? false
  }

  /// Whether the terminal draws `kind`.
  public func draws(_ kind: Kind) -> Bool { kinds?.contains(kind) ?? true }

  /// Takes what `event` says of the terminal (`resize`, `theme`, `motion`,
  /// `features`); whether anything changed.
  public mutating func apply(_ event: Event) -> Bool {
    let before = self
    switch event {
    case .resize(let resize):
      columns = resize.columns
      if let size = resize.cell {
        cell = size
      }
    case .theme(let theme):
      dark = theme.dark
    case .motion(let motion):
      reduceMotion = motion.reduce
    case .features(let update):
      features = Set(update.features)
    default:
      break
    }
    return self != before
  }
}
