// The program the README and the documentation's landing page show, whole. `swift build`
// builds it as a snippet; `LandingPageTests` runs the same call on `show`'s plain path.

// snippet.program
import TernSDK

try await show(
  Card("Deploy") {
    KV([KVItem("service", "api"), KVItem("region", "eu-west-1")])
  }
  .status(.done))
