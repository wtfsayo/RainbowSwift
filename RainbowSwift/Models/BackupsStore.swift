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
