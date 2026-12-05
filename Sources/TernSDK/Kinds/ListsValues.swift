import TernWire

/// A tab of a `tabs` (`items`).
public struct TabsItem: Hashable, PropValue, Sendable {
  /// The tab's id, which a `select` event names.
  let id: String
  /// Its label.
  let label: Spans

  var json: JSONValue {
    .object(["id": .string(id), "label": label.json])
  }

  /// A tab labeled `label`, whose id is `id`.
  public init(_ label: some SpansConvertible, id: String) {
    self.id = id
    self.label = label.spans
  }
}

/// A `tabs`'s look (`variant`). Any other name reads as ``underline``.
public struct TabsVariant: NamedValue, PropValue {
  /// A segmented control.
  public static let segmented = Self(rawValue: "segmented")
  /// Tabs over an underline, the default.
  public static let underline = Self(rawValue: "underline")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A prop the reference types as a string or a number, in the form it was written.
enum TextOrNumber: Hashable, Sendable {
  case text(String)
  case number(Int)

  var json: JSONValue {
    switch self {
    case .text(let text): .string(text)
    case .number(let number): .integer(number)
    }
  }
}

/// A crumb's id (`id` of an `items` entry of a `breadcrumb`): a string, or a number, which
/// the `select` event sends back as it was written.
public enum BreadcrumbID: ExpressibleByIntegerLiteral, ExpressibleByStringLiteral,
  Hashable, PropValue, Sendable
{
  /// An id written as a string.
  case string(String)
  /// An id written as a number.
  case number(Int)

  var json: JSONValue {
    switch self {
    case .string(let id): .string(id)
    case .number(let id): .integer(id)
    }
  }

  /// The id `json` names, or nil when it is neither a string nor a whole number.
  init?(json: JSONValue) {
    switch json {
    case .string(let id): self = .string(id)
    case .integer(let id): self = .number(id)
    default: return nil
    }
  }

  /// The id written as the number `value`.
  public init(integerLiteral value: Int) {
    self = .number(value)
  }

  /// The id written as the string `value`.
  public init(stringLiteral value: String) {
    self = .string(value)
  }
}

/// A crumb of a `breadcrumb` (`items`).
public struct BreadcrumbItem: Hashable, PropValue, Sendable {
  /// The crumb's id, which a `select` event names.
  let id: BreadcrumbID
  /// Its label, else its id.
  let label: String?
  /// Its icon, drawn before the label in the `chevron` look.
  let icon: IconName?
  /// The link a ⌘-click opens.
  let href: String?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": id.json]
    fields["label"] = label.map(JSONValue.string)
    fields["icon"] = icon?.json
    fields["href"] = href.map(JSONValue.string)
    return .object(fields)
  }

  /// A crumb labeled `label` (the id when nil), whose id is `id`, drawn after `icon`,
  /// and opening `href` on a ⌘-click (`href`).
  public init(
    _ label: String?, id: BreadcrumbID, icon: IconName? = nil, href: String? = nil
  ) {
    self.id = id
    self.label = label
    self.icon = icon
    self.href = href
  }
}

/// A `breadcrumb`'s look (`variant`). Any other name reads as ``chevron``.
public struct BreadcrumbVariant: NamedValue, PropValue {
  /// Sans crumbs with an optional icon and chevrons between them, the default.
  public static let chevron = Self(rawValue: "chevron")
  /// A mono path: `/` between dim parents and a strong leaf, with no icons.
  public static let path = Self(rawValue: "path")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `pager`'s look (`variant`). Any other name reads as ``range``.
public struct PagerVariant: NamedValue, PropValue {
  /// A table's foot: the item range and two arrows, the default.
  public static let range = Self(rawValue: "range")
  /// Page pills a person jumps between.
  public static let pages = Self(rawValue: "pages")
  /// A row closing a list that grows on demand, which asks for the next page.
  public static let more = Self(rawValue: "more")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `nav`'s look (`variant`). Any other name reads as ``pills``.
public struct NavVariant: NamedValue, PropValue {
  /// Items in a small well, the active one raised, the default.
  public static let pills = Self(rawValue: "pills")
  /// Text links over a hairline, the active one underlined.
  public static let links = Self(rawValue: "links")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A section of a `nav` (`items`): a link, or a group whose sub-items open a menu.
public struct NavItem: Hashable, PropValue, Sendable {
  /// The item's id, which `active`, `open` and a `select` event name.
  let id: String
  /// Its label, else its id.
  let label: String?
  /// Its icon.
  var icon: IconName?
  /// Its count, written as a string or a number.
  var count: TextOrNumber?
  /// Its sub-items.
  var items: [NavSubitem] = []

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id)]
    fields["label"] = label.map(JSONValue.string)
    fields["icon"] = icon?.json
    fields["count"] = count?.json
    if !items.isEmpty {
      fields["items"] = items.json
    }
    return .object(fields)
  }

  /// An item labeled `label` (the id when nil), whose id is `id`.
  public init(_ label: String?, id: String) {
    self.id = id
    self.label = label
  }

  /// This item drawn after `icon` (`icon`).
  public func icon(_ icon: IconName) -> Self {
    var copy = self
    copy.icon = icon
    return copy
  }

  /// This item with the string `count` after its label, such as `"new"` (`count`).
  public func count(_ count: String) -> Self {
    var copy = self
    copy.count = .text(count)
    return copy
  }

  /// This item with the number `count` after its label (`count`).
  public func count(_ count: Int) -> Self {
    var copy = self
    copy.count = .number(count)
    return copy
  }

  /// This item as a group that opens a menu of `items` (`items`).
  public func items(_ items: [NavSubitem]) -> Self {
    var copy = self
    copy.items = items
    return copy
  }
}

/// An entry of the menu a `nav`'s group opens (`items` of a ``NavItem``).
public struct NavSubitem: Hashable, PropValue, Sendable {
  /// The entry's id, which `active` and a `select` event name.
  let id: String
  /// Its label, else its id.
  let label: String?
  /// Its description, written as a string or a number.
  var detail: TextOrNumber?
  /// Its icon.
  var icon: IconName?

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id)]
    fields["label"] = label.map(JSONValue.string)
    fields["detail"] = detail?.json
    fields["icon"] = icon?.json
    return .object(fields)
  }

  /// An entry labeled `label` (the id when nil), whose id is `id`.
  public init(_ label: String?, id: String) {
    self.id = id
    self.label = label
  }

  /// This entry with the string `detail` as its description (`detail`).
  public func detail(_ detail: String) -> Self {
    var copy = self
    copy.detail = .text(detail)
    return copy
  }

  /// This entry with the number `detail` as its description (`detail`).
  public func detail(_ detail: Int) -> Self {
    var copy = self
    copy.detail = .number(detail)
    return copy
  }

  /// This entry drawn after `icon` (`icon`).
  public func icon(_ icon: IconName) -> Self {
    var copy = self
    copy.icon = icon
    return copy
  }
}

/// A `list`'s height cap (`max`): a number of lines, or a fraction of the window.
public enum ListMax: Hashable, PropValue, Sendable {
  /// This fraction of the window's height (`0.5` is half).
  case fraction(Double)
  /// This many lines of rows.
  case lines(Int)

  var json: JSONValue {
    switch self {
    case .fraction(let fraction): .number(fraction)
    case .lines(let count): .object(["lines": .integer(count)])
    }
  }
}

/// A `menu`'s look (`variant`). Any other name reads as ``default``.
public struct MenuVariant: NamedValue, PropValue {
  /// Roomy rows, the default.
  public static let `default` = Self(rawValue: "default")
  /// Compact rows.
  public static let dense = Self(rawValue: "dense")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// The edge of its trigger a `menu`'s popover lines up with (`align`). Any other name reads
/// as ``start``.
public struct MenuAlign: NamedValue, PropValue {
  /// The trigger's left edge, the default.
  public static let start = Self(rawValue: "start")
  /// The trigger's right edge.
  public static let end = Self(rawValue: "end")

  /// The name.
  public let rawValue: String

  /// The edge named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A `menubar` look (`variant`). Any other name reads as ``strip``.
public struct MenubarVariant: NamedValue, PropValue {
  /// A hairline strip across the width, the default; in the dock its menus open upward.
  public static let strip = Self(rawValue: "strip")
  /// A frosted capsule floating over an app, with an accent mark.
  public static let pill = Self(rawValue: "pill")

  /// The name.
  public let rawValue: String

  /// The look named `rawValue`.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A menu of a `menubar` (`menus`).
public struct MenubarMenu: PropValue, Sendable {
  /// The menu's id, which `open`, a `toggle` event and an `action` event's `item` name.
  let id: String
  /// Its title, else its id.
  let label: String?
  /// Its rows.
  let items: [MenuItem]

  var json: JSONValue {
    var fields: [String: JSONValue] = ["id": .string(id)]
    fields["label"] = label.map(JSONValue.string)
    fields["items"] = .array(items.map(\.json))
    return .object(fields)
  }

  /// A menu titled `label` (the id when nil), whose id is `id`, of `items`.
  public init(_ label: String?, id: String, items: [MenuItem]) {
    self.id = id
    self.label = label
    self.items = items
  }
}
