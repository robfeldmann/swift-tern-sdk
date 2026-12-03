/// Constants of the Tern Surface Protocol, version 1.
///
/// The protocol's reference is <https://docs.stencil.so/tern/protocol/>.
public enum TSPProtocol {
  /// The protocol version this package speaks.
  public static let version = 1

  /// The identifier that opens every message: `ESC _ tsp ; <verb> ; <body> ESC \`.
  public static let identifier = "tsp"

  /// The largest body, in bytes, sent in one message unless the terminal's `hello` reply
  /// names another; a larger body is split into chunks.
  public static let defaultBodyLimit = 65_536

  /// How many frames may be unacknowledged unless the terminal's `hello` reply names
  /// another count.
  public static let defaultCredits = 2

  /// The longest APC string a terminal takes, in bytes after `ESC _`, parameters
  /// included: a longer one is abandoned without an `error`, and the rest of it is the
  /// pane's text.
  public static let stringLimit = 262_144

  /// The largest body a chunked frame (`f`) may join to, in bytes.
  public static let joinedFrameLimit = 400_000_000

  /// The largest body a chunked message other than a frame may join to, in bytes
  /// (24 MiB).
  public static let joinedMessageLimit = 25_165_824

  /// How long a chunked message may wait for its next chunk before it is dropped.
  public static let chunkTimeout = Duration.seconds(1)

  /// How many levels a surface's document may hold, its root the first: an operation
  /// that would put a node deeper is rejected.
  public static let depthLimit = 64

  /// The node count, root included, that a surface's document may not reach: an `add`
  /// that would bring it to this many is rejected, so a document holds one node fewer.
  public static let nodeLimit = 200_000

  /// The most bytes a blob may hold once decoded (16 MiB): a larger one is rejected.
  public static let blobLimit = 16_777_216

  /// The most bytes of CSS a surface's stylesheets may hold together (256 KiB): a sheet
  /// that would pass it is rejected whole.
  public static let stylesheetLimit = 262_144
}
