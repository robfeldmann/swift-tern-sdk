/// A key the user pressed, or a paste, as a terminal's bytes say once the protocol's
/// messages are taken out: what a program reads when the input is not Tern's.
///
/// A paste is a key named `paste` whose ``text`` is the pasted text, as the Rust SDK
/// gives it.
public struct Key: Hashable, Sendable {
  /// The modifier keys held with a key, named as SwiftUI's `EventModifiers` names them,
  /// each bit the kitty keyboard protocol's bit for it.
  public struct Modifiers: Hashable, OptionSet, Sendable {
    /// Shift (kitty's bit 1).
    public static let shift = Self(rawValue: 1 << 0)
    /// Option, or Alt (kitty's bit 2; a legacy `ESC` before a key).
    public static let option = Self(rawValue: 1 << 1)
    /// Control (kitty's bit 4).
    public static let control = Self(rawValue: 1 << 2)
    /// Command, Super or Meta (kitty's bit 8, and its bit 32, which the Rust SDK reads as
    /// the same modifier).
    public static let command = Self(rawValue: 1 << 3)

    /// The modifiers as bits: kitty's modifier value less one, without its bit 32.
    public var rawValue: UInt8

    /// The modifiers whose bits `rawValue` sets.
    public init(rawValue: UInt8) {
      self.rawValue = rawValue
    }
  }

  /// The key's name, lowercase: a letter or symbol as it is unshifted (`a`, `1`, `/`), or
  /// a named key (`enter`, `escape`, `tab`, `backspace`, `up`, `f1`, `space`, …), or
  /// `paste`.
  public var name: String
  /// What the key types, as the terminal sent it (`A` for Shift and A), nil for a key
  /// that types nothing.
  public var text: String?
  /// The modifiers held with it.
  public var modifiers: Modifiers

  /// A key named `name` that types `text` with `modifiers` held.
  public init(name: String, text: String? = nil, modifiers: Modifiers = []) {
    self.name = name
    self.text = text
    self.modifiers = modifiers
  }
}
