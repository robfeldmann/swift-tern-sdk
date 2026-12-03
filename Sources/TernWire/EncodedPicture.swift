/// An encoded picture a terminal hands back to a program: the annotated `image` a `change`
/// event carries as its `value`, `{"mime", "data", "w", "h"}`.
///
/// `data` is the picture's bytes as standard base64, read and written as it arrived; a
/// crop makes the picture smaller than the one the program sent.
public struct EncodedPicture: JSONRepresentable {
  /// The picture's MIME type (`mime`), `image/png` or `image/jpeg`.
  public var mime: String
  /// The picture's bytes in standard base64 (`data`).
  public var data: String
  /// The picture's width in pixels (`w`).
  public var width: Int
  /// The picture's height in pixels (`h`).
  public var height: Int
  /// The picture's fields other than the ones above, kept as they arrived.
  public var otherFields: [String: JSONValue]

  /// The picture as JSON.
  public var json: JSONValue {
    var writer = FieldWriter(others: otherFields)
    writer.set("mime", mime)
    writer.set("data", data)
    writer.set("w", width)
    writer.set("h", height)
    return writer.json
  }

  /// A picture of `width` by `height` pixels whose bytes are `data` in base64.
  public init(
    mime: String, data: String, width: Int, height: Int,
    otherFields: [String: JSONValue] = [:]
  ) {
    self.mime = mime
    self.data = data
    self.width = width
    self.height = height
    self.otherFields = otherFields
  }

  /// Reads a picture.
  public init(json: JSONValue) throws(WireError) {
    var reader = try FieldReader(json, field: "value")
    mime = try reader.string("mime")
    data = try reader.string("data")
    width = try reader.integer("w")
    height = try reader.integer("h")
    otherFields = reader.others
  }
}
