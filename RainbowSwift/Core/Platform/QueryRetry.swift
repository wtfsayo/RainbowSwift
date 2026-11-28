import Foundation

/// @storesjs/stores createQueryStore retry semantics (dist/index.d.ts `retry` @default 5; `defaultRetryDelay`:
/// min(5s * 2^retryCount, 5min)). Runs `operation`, retrying failures up to `retries` times with that backoff;
/// cancellation stops immediately.
enum QueryRetry {
  static func run<T>(retries: Int = 5, _ operation: () async throws -> T) async throws -> T {
    var attempt = 0
    while true {
      do {
        return try await operation()
      } catch {
        guard !Task.isCancelled, attempt < retries else { throw error }
        try await Task.sleep(for: .seconds(min(5 * (1 << attempt), 300)))
        attempt += 1
      }
    }
  }
}
