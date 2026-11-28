import Foundation

// Store versions follow the corresponding RN stores; React Query uses buster 2.
enum WalletDataCache {
  static let summaryName = "summary"
  static let summaryVersion = 1
  private struct Entry<Value: Codable>: Codable {
    let version: Int
    let savedAt: Date
    let value: Value
  }
  private static let writes = DispatchQueue(label: "rainbow.wallet-cache.writes")
  private static var pending: [String: DispatchWorkItem] = [:]
  private static let tokenLimit = 512

  private static var directory: URL? {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
      .appendingPathComponent("WalletData", isDirectory: true)
  }

  private static func url(_ name: String, address: String, currency: String?) -> URL? {
    guard !address.isEmpty, let directory else { return nil }
    let key = ([name, address.lowercased()] + (currency.map { [$0.lowercased()] } ?? [])).joined(separator: "-")
    guard key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return nil }
    return directory.appendingPathComponent(key + ".json")
  }

  static func load<Value: Codable>(_ type: Value.Type, name: String, address: String, currency: String? = nil, version: Int, maxAge: TimeInterval? = nil) -> Value? {
    guard let url = url(name, address: address, currency: currency),
          let data = try? Data(contentsOf: url) else { return nil }
    guard let entry = try? JSONDecoder().decode(Entry<Value>.self, from: data),
          entry.version == version,
          maxAge.map({ Date().timeIntervalSince(entry.savedAt) <= $0 }) ?? true else {
      try? FileManager.default.removeItem(at: url)
      return nil
    }
    if name.hasPrefix("external-token-") {
      try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
    }
    return entry.value
  }

  static func save<Value: Codable>(_ value: Value, name: String, address: String, currency: String? = nil, version: Int) {
    guard let url = url(name, address: address, currency: currency),
          let data = try? JSONEncoder().encode(Entry(version: version, savedAt: Date(), value: value)) else { return }
    do {
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(to: url, options: .atomic)
      if name.hasPrefix("external-token-") { pruneTokens(in: url.deletingLastPathComponent()) }
    } catch {
      NSLog("Unable to save wallet cache: %@", error.localizedDescription)
    }
  }

  static func saveDebounced<Value: Codable>(_ value: Value, name: String, address: String, currency: String? = nil, version: Int) {
    guard let url = url(name, address: address, currency: currency) else { return }
    let key = url.path
    writes.async {
      pending[key]?.cancel()
      let work = DispatchWorkItem {
        save(value, name: name, address: address, currency: currency, version: version)
        pending.removeValue(forKey: key)
      }
      pending[key] = work
      writes.asyncAfter(deadline: .now() + 0.25, execute: work)
    }
  }

  static func remove(name: String, address: String, currency: String? = nil) {
    guard let url = url(name, address: address, currency: currency) else { return }
    writes.sync {
      pending.removeValue(forKey: url.path)?.cancel()
      try? FileManager.default.removeItem(at: url)
    }
  }

  static func removeWallet(address: String) throws {
    guard let directory else { throw CocoaError(.fileNoSuchFile) }
    let address = address.lowercased()
    func belongsToWallet(_ url: URL) -> Bool {
      url.deletingPathExtension().lastPathComponent.split(separator: "-").contains(Substring(address))
    }
    try writes.sync {
      for key in Array(pending.keys) where belongsToWallet(URL(fileURLWithPath: key)) {
        pending.removeValue(forKey: key)?.cancel()
      }
      guard FileManager.default.fileExists(atPath: directory.path) else { return }
      let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
      for file in files where belongsToWallet(file) {
        try FileManager.default.removeItem(at: file)
      }
    }
  }

  private static func pruneTokens(in directory: URL) {
    let files = ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
      .filter { $0.lastPathComponent.hasPrefix("external-token-") }
    guard files.count > tokenLimit else { return }
    let oldest = files.sorted {
      let left = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
      let right = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
      return left < right
    }
    for file in oldest.prefix(files.count - tokenLimit) { try? FileManager.default.removeItem(at: file) }
  }

  static var selectedAddress: String? {
    AccountStorage.selectedAccount()?.address
  }
}
