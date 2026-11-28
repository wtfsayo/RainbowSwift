// Port of src/features/backup/stores/backupsStore.ts
import Foundation

// Provider is determined by available cloud backups or a completed manual backup.
enum BackupProvider: String {
  case cloud, manual
}

enum BackupsStore {
  private static let providerKey = "backupProvider"

  static func isManuallyBackedUp(_ account: Account, wallets: [Account], defaults: UserDefaults = .standard) -> Bool {
    Preference<Bool>.manualBackup(account.groupID ?? account.id).value(in: defaults)
      || wallets.contains { wallet in
        wallet.groupID != nil && wallet.groupID == account.groupID
          && Preference<Bool>.manualBackup(wallet.id).value(in: defaults)
      }
  }

  static func markManualBackup(_ account: Account) {
    Preference<Bool>.manualBackup(account.groupID ?? account.id).set(true)
  }

  static func clearManualBackup(_ account: Account, defaults: UserDefaults = .standard) {
    Preference<Bool>.manualBackup(account.id).remove(in: defaults)
    if let groupID = account.groupID { Preference<Bool>.manualBackup(groupID).remove(in: defaults) }
  }

  static func shouldPrompt(account: Account, isDamaged: Bool, now: Date = Date()) -> Bool {
    let lastPrompt = Preference<Double>.lastBackupPromptAt.value
    let count = Preference<Int>.timesPromptedForBackup.value
    let cooldown = 7.0 * 24 * 60 * 60 * 1000 * Double(count + 1)
    return !account.isReadOnly && account.ledgerDeviceID == nil && account.imported != true && !isDamaged
      && account.backedUp != true && !Preference<Bool>.manualBackup(account.groupID ?? account.id).value
      && (lastPrompt == 0 || now.timeIntervalSince1970 * 1000 - lastPrompt >= cooldown)
  }

  static var backupProvider: BackupProvider? {
    get { UserDefaults.standard.string(forKey: providerKey).flatMap(BackupProvider.init(rawValue:)) }
    set { UserDefaults.standard.set(newValue?.rawValue, forKey: providerKey) }
  }

  static func recordPromptDismissal() {
    if Preference<Int>.timesPromptedForBackup.value == 0 { Preference<Int>.timesPromptedForBackup.set(1) }
    Preference<Double>.lastBackupPromptAt.set(Date().timeIntervalSince1970 * 1000)
  }
}

enum CloudBackupStatus {
  case initializing, syncing, fetching
  case failedToInitialize(String)
  case ready, notAvailable, inProgress
  case error(String)
  case success
}


@MainActor @Observable
final class CloudBackupsState {
  static let shared = CloudBackupsState()

  private(set) var isAvailable = false

  func refreshAvailability() async {
    isAvailable = await CloudBackupService.isAvailable()
  }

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
        do {
          try await CloudBackupService.listWithRetry(nextSequence: {
            self.listingSequence += 1
            return self.listingSequence
          }, onSuccess: { fetched, sequence in
            self.publish(fetched, sequence: sequence)
          })
          lastError = nil
        } catch CloudBackupError.unavailable {
          lastPublishedListing = listingSequence
          files = []
          BackupsStore.backupProvider = nil
          status = .notAvailable
          lastError = CloudBackupError.unavailable
        } catch {
          lastError = error
          if lastPublishedListing == publishedAtStart {
            status = .failedToInitialize(error.localizedDescription)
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
