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

@MainActor @Observable
final class CloudBackupsState {
  static let shared = CloudBackupsState()

  private(set) var files: [CloudBackupFile] = []
  private(set) var isLoading = false
  private(set) var errorMessage: String?
  private var refreshTask: Task<Void, Error>?
  private var refreshPending = false

  func refresh() async throws {
    if let refreshTask {
      refreshPending = true
      return try await refreshTask.value
    }
    isLoading = true
    let task = Task { @MainActor in
      defer {
        isLoading = false
        refreshTask = nil
      }
      var lastError: Error?
      repeat {
        refreshPending = false
        do {
          let fetched = try await Task.detached { try CloudBackupService.list() }.value
          let latest = fetched.max { ($0.lastModified ?? .distantPast) < ($1.lastModified ?? .distantPast) }
          files = fetched.sorted { left, right in
            if left.id == latest?.id { return right.id != latest?.id }
            if right.id == latest?.id { return false }
            return left.date > right.date
          }
          errorMessage = nil
          lastError = nil
        } catch {
          errorMessage = error.localizedDescription
          lastError = error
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
