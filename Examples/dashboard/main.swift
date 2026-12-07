import Foundation
import TernSDK

exit(
  await runDashboard(
    environment: ProcessInfo.processInfo.environment,
    connect: { try await Session<Action>.connect(app: $0) },
    standardOutput: { try? FileHandle.standardOutput.write(contentsOf: Data($0.utf8)) },
    standardError: { try? FileHandle.standardError.write(contentsOf: Data($0.utf8)) }))
