/// How the Rust SDK writes a float: as a key, as `serde_json` writes a number, and as
/// Rust's `Display` writes an `f64`.
enum DecimalText {
  /// The shortest digits that read back as `magnitude`, a finite number above zero, and
  /// where its point goes: the value is `0.<digits>` times ten to `point`. Swift writes
  /// the same digits as Rust does, but moves to an exponent at other magnitudes, so the
  /// digits are taken and placed again.
  private static func shortest(_ magnitude: Double) -> (digits: String, point: Int) {
    let written = magnitude.description
    let mantissa = written.prefix { $0 != "e" }
    // The exponent, `e-05` or `e+16` when there is one: its sign, then its digits.
    let exponentText = written[mantissa.endIndex...].dropFirst()
    let power = exponentText.reduce(0) { total, character in
      character.wholeNumberValue.map { total * 10 + $0 } ?? total
    }
    let exponent = exponentText.first == "-" ? -power : power
    let whole = mantissa.prefix { $0 != "." }
    let all = mantissa.filter { $0 != "." }
    let leading = all.prefix { $0 == "0" }.count
    let digits = String(all.dropFirst(leading).reversed().drop { $0 == "0" }.reversed())
    return (digits, whole.count + exponent - leading)
  }

  /// `value` in plain decimal when its magnitude is at least `1e-5` and below `1e16`, with
  /// `.0` when it is whole (`100.0`, `0.00001`, `9500000000000000.0`), and otherwise with
  /// an exponent (`1e16`, `1.5e-10`), which carries a `+` when `plusSign`; zero is `0.0`
  /// or `-0.0`. `serde_json` writes a number so, without the `+`.
  static func scientific(_ value: Double, plusSign: Bool) -> String {
    guard value.isFinite else {
      return value.description
    }
    let sign = value.sign == .minus ? "-" : ""
    guard value != 0 else {
      return sign + "0.0"
    }
    let (digits, point) = shortest(value.magnitude)
    let length = digits.count
    if point >= length && point <= 16 {
      return sign + digits + String(repeating: "0", count: point - length) + ".0"
    }
    if point > 0 && point <= 16 {
      return sign + digits.prefix(point) + "." + digits.dropFirst(point)
    }
    if point > -5 && point <= 0 {
      return sign + "0." + String(repeating: "0", count: -point) + digits
    }
    let fraction = length > 1 ? "." + digits.dropFirst() : ""
    let power = point - 1
    return sign + digits.prefix(1) + fraction + "e"
      + (power < 0 ? "-" : plusSign ? "+" : "")
      + String(power.magnitude)
  }

  /// `value` as Rust's `Display` writes an `f64`: the shortest digits that read back as
  /// it, in plain decimal at every magnitude and with no `.0` when it is whole (`72`,
  /// `0.6`, `1000000000000000000000`); zero is `0` or `-0`.
  static func display(_ value: Double) -> String {
    if value.isNaN {
      return "NaN"
    }
    guard value.isFinite else {
      return value < 0 ? "-inf" : "inf"
    }
    let sign = value.sign == .minus ? "-" : ""
    guard value != 0 else {
      return sign + "0"
    }
    let (digits, point) = shortest(value.magnitude)
    if point >= digits.count {
      return sign + digits + String(repeating: "0", count: point - digits.count)
    }
    if point > 0 {
      return sign + digits.prefix(point) + "." + digits.dropFirst(point)
    }
    return sign + "0." + String(repeating: "0", count: -point) + digits
  }
}
