import CustomDump
import TernCore
import TernScripts
import TernWire
import Testing

/// `plain` where a number becomes a count, an index or a cite's number: as Rust's `as`
/// makes an integer of a float, a number too large for the integer is the largest, a
/// negative one is 0, and nothing traps.
struct PlainTextSaturationTests {
  /// The text of the view whose `main` is a `col` of `children`, a JSON array.
  private static func text(of children: String) throws -> String {
    let view = try JSONValue(
      parsing: Array(#"{"main":{"k":"col","c":\#(children)}}"#.utf8))
    var reconciler = Reconciler(surface: "s1")
    _ = try reconciler.reconcile(ReconcilerVectors.view(view))
    return plain(reconciler.document.regions, columns: 80)
  }

  @Test(
    arguments: [
      ("1e30", "a[18446744073709551615]\n"),
      ("1e300", "a[18446744073709551615]\n"),
      ("1e19", "a[10000000000000000000]\n"),
      ("9223372036854775808", "a[9223372036854775808]\n"),
      ("18446744073709551615", "a[18446744073709551615]\n"),
      ("18446744073709551616", "a[18446744073709551615]\n"),
    ])
  func `a cite's number too large for an integer is the largest`(
    number: String, expected: String
  ) throws {
    let text = try Self.text(
      of: #"[{"k":"text","p":{"spans":[{"t":"a","cite":{"href":"h","n":\#(number)}}]}}]"#)
    expectNoDifference(text, expected)
  }

  @Test(
    arguments: [
      ("1e300", "123456789012\n"),
      ("1e19", "123456789012\n"),
      ("-5", "1\n"),
      ("0.5", "1\n"),
    ])
  func `an otp's length is held to 1 through 12 where it is too large or negative`(
    length: String, expected: String
  ) throws {
    let text = try Self.text(
      of: #"[{"k":"otp","p":{"length":\#(length),"text":"123456789012345"}}]"#)
    expectNoDifference(text, expected)
  }

  @Test(
    arguments: [
      ("1e300", "third\n"),
      ("1e19", "third\n"),
      ("-1e300", "first\n"),
      ("-1", "first\n"),
      ("1.9", "second\n"),
    ])
  func `a carousel's index is held to its children where it is too large or negative`(
    index: String, expected: String
  ) throws {
    let text = try Self.text(
      of: """
        [{"k":"carousel","p":{"index":\(index)},"c":[
        {"k":"text","p":{"text":"first"}},
        {"k":"text","p":{"text":"second"}},
        {"k":"text","p":{"text":"third"}}]}]
        """)
    expectNoDifference(text, expected)
  }

  @Test(
    arguments: [
      ("stopped", "1e300", "5124095576030431h 0m\n"),
      ("stopped", "-1e300", "5124095576030431h 0m\n"),
      ("age", "1.8446744073709552e19", "5124095576030h 25m\n"),
    ])
  func `an elapsed's duration too large for an integer is the largest`(
    prop: String, milliseconds: String, expected: String
  ) throws {
    let text = try Self.text(of: #"[{"k":"elapsed","p":{"\#(prop)":\#(milliseconds)}}]"#)
    expectNoDifference(text, expected)
  }

  @Test
  func `a chart's span too large to scale and a bar's value past its range do not trap`()
    throws
  {
    let text = try Self.text(
      of: """
        [{"k":"chart","p":{"kind":"line","series":[
        {"value":1.7976931348623157e308},{"value":-1.7976931348623157e308},{"value":0}]}},
        {"k":"progress","p":{"value":1e300}},{"k":"progress","p":{"value":-1e300}}]
        """)
    expectNoDifference(text, "▁▁▁\n[##########] 100%\n[----------] 0%\n")
  }
}
