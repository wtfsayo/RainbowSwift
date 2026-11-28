// Port of src/features/backup/stores/backupsStore.ts
import Foundation

// Provider is determined by available cloud backups or a completed manual backup.
enum BackupProvider: String {
  case cloud, manual
}

enum BackupsStore {
  private static let providerKey = "backupProvider"
  private static let promptCountKey = "timesPromptedForBackup"
  private static let promptDateKey = "lastBackupPromptAt"

  static var backupProvider: BackupProvider? {
    get { UserDefaults.standard.string(forKey: providerKey).flatMap(BackupProvider.init(rawValue:)) }
    set { UserDefaults.standard.set(newValue?.rawValue, forKey: providerKey) }
  }

  static func recordPromptDismissal() {
    let defaults = UserDefaults.standard
    if defaults.integer(forKey: promptCountKey) == 0 { defaults.set(1, forKey: promptCountKey) }
    defaults.set(Date().timeIntervalSince1970 * 1000, forKey: promptDateKey)
  }
}

enum CloudBackupStatus {
  case initializing, syncing, fetching
  case failedToInitialize(String)
  case ready, notAvailable, inProgress
  case error(String)
  case success
}

private final class CloudBackupListing: @unchecked Sendable {
  private let lock = NSLock()
  private var continuation: CheckedContinuation<[CloudBackupFile], Error>?

  init(_ continuation: CheckedContinuation<[CloudBackupFile], Error>) {
    self.continuation = continuation
  }

  func finish(_ result: Result<[CloudBackupFile], Error>) {
    lock.lock()
    let continuation = self.continuation
    self.continuation = nil
    lock.unlock()
    continuation?.resume(with: result)
  }
}

@MainActor @Observable
final class CloudBackupsState {
  static let shared = CloudBackupsState()

  private(set) var files: [CloudBackupFile] = []
  private(set) var status: CloudBackupStatus = .initializing
  var isLoading: Bool {
    switch status {
    case .initializing, .syncing, .fetching: return true
    default: return false
    }
  }
  var errorMessage: String? {
    switch status {
    case .failedToInitialize(let message), .error(let message): return message
    case .notAvailable: return CloudBackupError.unavailable.localizedDescription
    default: return nil
    }
  }
  private var refreshTask: Task<Void, Error>?
  private var refreshPending = false
  private var listingSequence = 0
  private var lastPublishedListing = 0

  private func publish(_ fetched: [CloudBackupFile], sequence: Int) {
    guard sequence > lastPublishedListing else { return }
    lastPublishedListing = sequence
    let latest = fetched.max { ($0.lastModified ?? .distantPast) < ($1.lastModified ?? .distantPast) }
    files = fetched.sorted { left, right in
      if left.id == latest?.id { return right.id != latest?.id }
      if right.id == latest?.id { return false }
      return left.date > right.date
    }
    status = .ready
  }

  func refresh() async throws {
    if let refreshTask {
      refreshPending = true
      return try await refreshTask.value
    }
    status = .fetching
    let task = Task { @MainActor in
      defer {
        refreshTask = nil
      }
      var lastError: Error?
      repeat {
        status = .fetching
        refreshPending = false
        let publishedAtStart = lastPublishedListing
        for attempt in 0...3 {
          listingSequence += 1
          let sequence = listingSequence
          do {
            _ = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[CloudBackupFile], Error>) in
              let listing = CloudBackupListing(continuation)
              DispatchQueue.global().async {
                let result = Result { try CloudBackupService.list() }
                Task { @MainActor in
                  if case .success(let fetched) = result {
                    self.publish(fetched, sequence: sequence)
                  }
                  listing.finish(result)
                }
              }
              DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
                listing.finish(.failure(URLError(.timedOut)))
              }
            }
            lastError = nil
            break
          } catch CloudBackupError.unavailable {
            lastPublishedListing = sequence
            files = []
            BackupsStore.backupProvider = nil
            status = .notAvailable
            lastError = CloudBackupError.unavailable
            break
          } catch {
            lastError = error
            if attempt == 3 && lastPublishedListing == publishedAtStart {
              status = .failedToInitialize(error.localizedDescription)
            }
          }
        }
      } while refreshPending
      if let lastError { throw lastError }
    }
    refreshTask = task
    try await task.value
  }

  func clear() {
    files = []
  }
}
