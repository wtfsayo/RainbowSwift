import Foundation

enum RnbwClaimPolling {
  // RN pollClaimStatus.ts:5-7 uses one-second polling with a one-minute timeout.
  static func wait<Value>(_ fetch: () async throws -> (Value, String)) async throws -> Value {
    let start = Date()
    while true {
      let (value, status) = try await fetch()
      switch status {
      case "CLAIM_STATUS_CONFIRMED": return value
      case "CLAIM_STATUS_PENDING", "CLAIM_STATUS_UNSPECIFIED":
        guard Date().timeIntervalSince(start) <= 60 else { throw URLError(.timedOut) }
        try await Task.sleep(for: .seconds(1))
      default: throw URLError(.badServerResponse)
      }
    }
  }
}
