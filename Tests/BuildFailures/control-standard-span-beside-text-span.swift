import TernSDK

enum AppAction {
  case refresh
}

/// The standard library's `Span` is written bare in a file that imports `TernSDK`, beside the
/// SDK's `TextSpan`: no type of the SDK takes its name, so this must build.
func count(_ bytes: Span<UInt8>) -> Int {
  bytes.count
}

func page(_ bytes: [UInt8]) -> some Element<AppAction> {
  Col {
    Text(TextSpan("\(count(bytes.span))", .num), " bytes")
    Button("Refresh", action: .refresh)
  }
}
