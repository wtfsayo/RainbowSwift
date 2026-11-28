import Foundation

extension Preference where Value == Int {
  static var timesPromptedForBackup: Self { Self(key: "timesPromptedForBackup", defaultValue: 0) }
}

extension Preference where Value == Double {
  static var lastBackupPromptAt: Self { Self(key: "lastBackupPromptAt", defaultValue: 0) }
}

extension Preference where Value == Bool {
  static func manualBackup(_ id: UUID) -> Self { Self(key: "manualBackup.\(id.uuidString)", defaultValue: false) }
}

let cloudBackupPasswordMinLength = 8

func isCloudBackupPasswordValid(_ password: String) -> Bool {
  password.utf16.count >= cloudBackupPasswordMinLength
}

struct CloudBackupFile: Identifiable {
  let name: String
  let date: Date
  let lastModified: Date?
  var id: String { name }
}

enum CloudBackupError: LocalizedError {
  case unavailable, invalidBackup, encryptionFailed, decryptionFailed

  var errorDescription: String? {
    switch self {
    case .unavailable: return "iCloud Drive is unavailable."
    case .invalidBackup: return "Backup data is malformed."
    case .encryptionFailed: return "Could not encrypt the backup."
    case .decryptionFailed: return "Could not decrypt the backup. Check your password."
    }
  }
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

// rainbow/src/handlers/cloudBackup.ts and src/features/backup/{backup,backupFile}.ts.
// Call off the main thread: coordinated reads of an evicted document wait for iCloud to download it.
enum CloudBackupService {
  @MainActor
  static func createBackup(app: AppModel, account: Account?, password: String, addToCurrentBackup: Bool = true) async throws {
    let date = Date()
    let accounts = CloudBackupPayload.eligibleAccounts(app.wallets, account: account)
    let data = try await CloudBackupPayload.make(app: app, account: account, now: date)
    let existing = account != nil && addToCurrentBackup
      ? try await Task.detached { try list().first }.value : nil
    let file: CloudBackupFile
    if account != nil, addToCurrentBackup, let existing {
      try await Task.detached { try addWallet(data, password: password, to: existing) }.value
      file = existing
    } else {
      file = try await Task.detached { try save(data, password: password) }.value
    }
    try LocalBackupPassword.save(password)
    app.markBackedUp(Set(accounts.map(\.id)), type: .cloud, date: file.date, file: file.name)
    BackupsStore.backupProvider = .cloud
  }

  private static let containerID = "iCloud.me.rainbowswift.app"

  static func isAvailable() async -> Bool {
    await Task.detached {
      FileManager.default.url(forUbiquityContainerIdentifier: containerID) != nil
    }.value
  }

  private static func directory() throws -> URL {
    guard let container = FileManager.default.url(forUbiquityContainerIdentifier: containerID) else {
      throw CloudBackupError.unavailable
    }
    return container.appendingPathComponent("Documents/rainbow.me/wallet-backups", isDirectory: true)
  }

  @MainActor
  static func listWithRetry(nextSequence: () -> Int, onSuccess: @escaping @MainActor ([CloudBackupFile], Int) -> Void) async throws {
    for attempt in 0...3 {
      let sequence = nextSequence()
      do {
        _ = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[CloudBackupFile], Error>) in
          let listing = CloudBackupListing(continuation)
          DispatchQueue.global().async {
            let result = Result { try list() }
            Task { @MainActor in
              if case .success(let files) = result { onSuccess(files, sequence) }
              listing.finish(result)
            }
          }
          DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
            listing.finish(.failure(URLError(.timedOut)))
          }
        }
        return
      } catch CloudBackupError.unavailable {
        throw CloudBackupError.unavailable
      } catch {
        if attempt == 3 { throw error }
      }
    }
  }

  static func list() throws -> [CloudBackupFile] {
    let directory = try Self.directory()
    do {
      return try coordinate(directory, .read(.immediatelyAvailableMetadataOnly)) { directory in
        let entries = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey])
        var files = [String: CloudBackupFile]()
        for entry in entries {
          var name = entry.lastPathComponent
          if name.hasPrefix("."), name.hasSuffix(".icloud") {
            name = String(name.dropFirst().dropLast(".icloud".count))
          }
          let values = try entry.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
          guard let milliseconds = timestamp(in: name), values.isRegularFile == true else { continue }
          files[name] = CloudBackupFile(name: name, date: Date(timeIntervalSince1970: Double(milliseconds) / 1000), lastModified: values.contentModificationDate)
        }
        var ordered = files.values.sorted { $0.date > $1.date }
        if let latest = ordered.indices.max(by: {
          (ordered[$0].lastModified ?? .distantPast) < (ordered[$1].lastModified ?? .distantPast)
        }) {
          let file = ordered.remove(at: latest)
          ordered.insert(file, at: 0)
        }
        return ordered
      }
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
      return []
    }
  }

  @discardableResult
  static func save(_ data: Data, password: String) throws -> CloudBackupFile {
    let directory = try Self.directory()
    let milliseconds = try CloudBackupPayload.timestamp(data)
    let encrypted = try RainbowBackupCipher.encrypt(data, password: password)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let destination = directory.appendingPathComponent("backup_\(milliseconds).json", isDirectory: false)
    try coordinate(destination, .write([])) { url in
      let placeholder = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).icloud")
      guard !FileManager.default.fileExists(atPath: url.path), !FileManager.default.fileExists(atPath: placeholder.path) else {
        throw CocoaError(.fileWriteFileExists)
      }
      try encrypted.write(to: url, options: .atomic)
    }
    return CloudBackupFile(name: destination.lastPathComponent,
                           date: Date(timeIntervalSince1970: Double(milliseconds) / 1000), lastModified: nil)
  }

  static func addWallet(_ data: Data, password: String, to file: CloudBackupFile) throws {
    let existing = try read(file, password: password)
    let merged = try CloudBackupPayload.merge(existing, with: data)
    let encrypted = try RainbowBackupCipher.encrypt(merged, password: password)
    try coordinate(try fileURL(file), .write([])) { try encrypted.write(to: $0, options: .atomic) }
  }

  static func read(_ file: CloudBackupFile, password: String) throws -> Data {
    let url = try fileURL(file)
    // Foundation waits for the contents before granting this access (unlike the metadata-only list).
    let encrypted = try coordinate(url, .read(.withoutChanges)) { try Data(contentsOf: $0) }
    let plaintext = try RainbowBackupCipher.decrypt(encrypted, password: password)
    _ = try CloudBackupPayload.timestamp(plaintext)
    return plaintext
  }

  static func delete(_ file: CloudBackupFile) throws {
    try coordinate(try fileURL(file), .write(.forDeleting)) { url in
      guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { throw CloudBackupError.invalidBackup }
      try FileManager.default.removeItem(at: url)
    }
  }

  private static func fileURL(_ file: CloudBackupFile) throws -> URL {
    guard timestamp(in: file.name) != nil else { throw CloudBackupError.invalidBackup }
    return try directory().appendingPathComponent(file.name, isDirectory: false)
  }

  private static func timestamp(in name: String) -> Int64? {
    guard name.hasPrefix("backup_"), name.hasSuffix(".json") else { return nil }
    let digits = name.dropFirst("backup_".count).dropLast(".json".count)
    guard digits.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
    return Int64(digits)
  }


  private enum Access {
    case read(NSFileCoordinator.ReadingOptions)
    case write(NSFileCoordinator.WritingOptions)
  }

  private static func coordinate<T>(_ url: URL, _ access: Access, _ body: @escaping (URL) throws -> T) throws -> T {
    let coordinator = NSFileCoordinator(filePresenter: nil)
    var coordinationError: NSError?
    var result: Result<T, Error>?
    let accessor: (URL) -> Void = { resolved in result = Result { try body(resolved) } }
    switch access {
    case .read(let options):
      coordinator.coordinate(readingItemAt: url, options: options, error: &coordinationError, byAccessor: accessor)
    case .write(let options):
      coordinator.coordinate(writingItemAt: url, options: options, error: &coordinationError, byAccessor: accessor)
    }
    if let coordinationError { throw coordinationError }
    guard let result else { throw CocoaError(.userCancelled) }
    return try result.get()
  }
}
