import Foundation
import OSLog

enum Log {
  enum Level: String, Codable { case debug, info, warn, error }

  struct Entry: Codable, Identifiable {
    let id: UUID
    let date: Date
    let level: Level
    let message: String
  }

  private static let lock = NSLock()
  private static let capacity = 500
  private static let fileURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("rainbow-logs.json")
  private static let systemLog = Logger(subsystem: Bundle.main.bundleIdentifier ?? "RainbowSwift", category: "Log")
  private static var entries: [Entry] = load()

  static func debug(_ message: String) { append(.debug, message) }
  static func info(_ message: String) { append(.info, message) }
  static func warn(_ message: String) { append(.warn, message) }
  static func error(_ message: String) { append(.error, message) }

  static func snapshot() -> [Entry] {
    lock.lock()
    defer { lock.unlock() }
    return entries
  }

  private static func append(_ level: Level, _ message: String) {
    lock.lock()
    defer { lock.unlock() }
    entries.append(Entry(id: UUID(), date: Date(), level: level, message: message))
    if entries.count > capacity { entries.removeFirst(entries.count - capacity) }
    do {
      try JSONEncoder().encode(entries).write(to: fileURL, options: .atomic)
    } catch {
      systemLog.error("Could not save log buffer: \(error.localizedDescription, privacy: .public)")
    }
  }

  private static func load() -> [Entry] {
    guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
    do {
      let stored = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: fileURL))
      return Array(stored.suffix(capacity))
    } catch {
      systemLog.error("Could not load log buffer: \(error.localizedDescription, privacy: .public)")
      return []
    }
  }
}
