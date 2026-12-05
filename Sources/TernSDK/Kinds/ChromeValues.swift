import TernWire

/// Which group of a `status` a `seg` sits in (`side`). Any other name reads as
/// ``left``.
public struct SegSide: NamedValue, PropValue {
  /// The left group, the default.
  public static let left = Self(rawValue: "left")
  /// The right group, pushed to the strip's right edge.
  public static let right = Self(rawValue: "right")

  /// The name.
  public let rawValue: String

  /// The side named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// Which side of a node an `overlay` anchored to it goes on (`anchor.side`). Any other
/// name reads as ``below``.
public struct OverlayAnchorSide: NamedValue, PropValue {
  /// Above the node.
  public static let above = Self(rawValue: "above")
  /// Below the node, the default.
  public static let below = Self(rawValue: "below")

  /// The name.
  public let rawValue: String

  /// The side named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// Where an `overlay`'s card goes in the layer (`anchor`).
public enum OverlayAnchor: Hashable, PropValue, Sendable {
  /// Horizontally centered, near the bottom of the layer.
  case bottom
  /// Beside the caret of the `editor` or `input` whose full id is `id`.
  case caret(String)
  /// Centered in the layer, the default.
  case center
  /// Beside the node whose full id is `id`, on `side` of it (below by default).
  case node(String, side: OverlayAnchorSide? = nil)
  /// Horizontally centered, near the top of the layer.
  case top

  var json: JSONValue {
    switch self {
    case .bottom: .string("bottom")
    case .caret(let id): .object(["caret": .string(id)])
    case .center: .string("center")
    case .node(let id, let side):
      if let side {
        .object(["node": .string(id), "side": side.json])
      } else {
        .object(["node": .string(id)])
      }
    case .top: .string("top")
    }
  }
}

/// The edge of the layer an `overlay` docks to (`side`): a sheet on `right` or `left`, a
/// drawer on `bottom`. Any other name docks nowhere.
public struct OverlaySide: NamedValue, PropValue {
  /// A full-height sheet on the right edge.
  public static let right = Self(rawValue: "right")
  /// A full-height sheet on the left edge.
  public static let left = Self(rawValue: "left")
  /// A drawer along the bottom edge.
  public static let bottom = Self(rawValue: "bottom")

  /// The name.
  public let rawValue: String

  /// The side named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How a docked `overlay` sits against its edge (`variant`). Any other name reads as
/// ``edge``.
public struct OverlayVariant: NamedValue, PropValue {
  /// Flush with the edge, the default.
  public static let edge = Self(rawValue: "edge")
  /// Floating 8 px off the edge with rounded corners.
  public static let inset = Self(rawValue: "inset")

  /// The name.
  public let rawValue: String

  /// The variant named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// How large an `overlay` is (`size`): the card's width, or with a `side` a sheet's width
/// or a drawer's height, each given below as the card's, the sheet's and the drawer's.
public enum OverlaySize: Hashable, PropValue, Sendable {
  /// This fraction of the layer, in (0, 1], which only a docked overlay honors.
  case fraction(Double)
  /// A sheet filling the layer.
  case full
  /// 720 px wide; a sheet 560 px wide, a drawer 75 % of the layer tall.
  case lg
  /// 480 px wide, the default of an overlay not anchored to a node or caret; a sheet
  /// 400 px wide, a drawer half the layer tall.
  case md
  /// 320 px wide; a sheet 320 px wide, a drawer 33 % of the layer tall.
  case sm

  var json: JSONValue {
    switch self {
    case .fraction(let fraction): .number(fraction)
    case .full: .string("full")
    case .lg: .string("lg")
    case .md: .string("md")
    case .sm: .string("sm")
    }
  }
}
