import Foundation
import TernSDK

exit(
  await runDashboard(
    environment: ProcessInfo.processInfo.environment,
    connect: { configuration in
      #if os(macOS) || os(Linux) || os(Windows)
        try await Session<Action>.connect(configuration)
      #else
        nil
      #endif
    },
    standardOutput: { try? FileHandle.standardOutput.write(contentsOf: Data($0.utf8)) },
    standardError: { try? FileHandle.standardError.write(contentsOf: Data($0.utf8)) }))
