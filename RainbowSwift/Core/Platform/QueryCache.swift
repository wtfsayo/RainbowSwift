import Foundation

/// @storesjs/stores createQueryStore caching semantics, as relied on by src/navigation/prefetchRegistry.ts:
/// - one in-flight request per key; concurrent callers (prefetch + screen) share it;
/// - `staleTime` before a cached value is refetched, `cacheTime` before it is dropped;
/// - callers render `cached(_:)` immediately (stale-while-revalidate) and a failed refresh never discards data;
/// - the request runs in an unstructured task, so a consumer that goes away (sheet dismissed) does not cancel
///   the fetch other consumers are waiting on.
@MainActor final class QueryCache<Key: Hashable, Value> {
  struct Entry {
    let value: Value
    let fetchedAt: Date
  }

  let staleTime: TimeInterval
  let cacheTime: TimeInterval
  let maxEntries: Int
  private var entries: [Key: Entry] = [:]
  private var inFlight: [Key: Task<Value, Error>] = [:]

  init(staleTime: TimeInterval, cacheTime: TimeInterval, maxEntries: Int = 50) {
    self.staleTime = staleTime
    self.cacheTime = cacheTime
    self.maxEntries = maxEntries
  }

  /// The cached entry regardless of staleness, or nil once it is older than `cacheTime`.
  func cached(_ key: Key) -> Entry? {
    guard let entry = entries[key] else { return nil }
    guard Date().timeIntervalSince(entry.fetchedAt) < cacheTime else {
      entries[key] = nil
      return nil
    }
    return entry
  }

  func isFresh(_ key: Key) -> Bool {
    cached(key).map { Date().timeIntervalSince($0.fetchedAt) < staleTime } ?? false
  }

  /// Returns a fresh cached value, else joins the in-flight request for `key`, else starts one.
  /// `force` skips the fresh-value shortcut but still joins a request already in flight.
  func fetch(_ key: Key, force: Bool = false, _ fetcher: @escaping () async throws -> Value) async throws -> Value {
    if !force, isFresh(key), let entry = cached(key) { return entry.value }
    if let running = inFlight[key] { return try await running.value }
    let task = Task { () throws -> Value in
      defer { inFlight[key] = nil }
      let value = try await fetcher()
      set(value, for: key)
      return value
    }
    inFlight[key] = task
    return try await task.value
  }

  /// Warms `key` without a consumer; failures are dropped (the screen's own fetch surfaces errors).
  func prefetch(_ key: Key, _ fetcher: @escaping () async throws -> Value) {
    guard !isFresh(key), inFlight[key] == nil else { return }
    Task { _ = try? await fetch(key, fetcher) }
  }

  /// Writes a value obtained outside `fetch` (for example a polling loop merging incremental updates).
  func set(_ value: Value, for key: Key, fetchedAt: Date = Date()) {
    entries[key] = Entry(value: value, fetchedAt: fetchedAt)
    let now = Date()
    entries = entries.filter { now.timeIntervalSince($0.value.fetchedAt) < cacheTime }
    if entries.count > maxEntries {
      let overflow = entries.sorted { $0.value.fetchedAt < $1.value.fetchedAt }.prefix(entries.count - maxEntries)
      for (oldKey, _) in overflow { entries[oldKey] = nil }
    }
  }
}
