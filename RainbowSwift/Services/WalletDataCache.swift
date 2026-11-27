import Foundation

// Store versions follow the corresponding RN stores; React Query uses buster 2.
enum WalletDataCache {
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

  static func removeWallet(address: String) {
    let proxy = load(String.self, name: "polymarket-wallet", address: address, version: 1)
    let addresses = Set([address.lowercased(), proxy?.lowercased()].compactMap { $0 })
    let prefixes = ["assets-", "positions-", "nfts-", "activity-", "claimables-", "rewards-", "perps-", "summary-", "featured-results-", "polymarket-wallet-", "polymarket-balance-", "polymarket-positions-", "token-interactions-"]
    guard let directory else { return }
    writes.sync {
      let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
      for file in files {
        let name = file.deletingPathExtension().lastPathComponent
        guard prefixes.contains(where: { name.hasPrefix($0) }),
              !addresses.isDisjoint(with: Set(name.split(separator: "-").map(String.init))) else { continue }
        pending.removeValue(forKey: file.path)?.cancel()
        try? FileManager.default.removeItem(at: file)
      }
      for key in Array(pending.keys) {
        let name = URL(fileURLWithPath: key).deletingPathExtension().lastPathComponent
        if prefixes.contains(where: { name.hasPrefix($0) }),
           !addresses.isDisjoint(with: Set(name.split(separator: "-").map(String.init))) {
          pending.removeValue(forKey: key)?.cancel()
        }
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
    let defaults = UserDefaults.standard
    guard let data = defaults.data(forKey: "wallets"),
          let accounts = try? JSONDecoder().decode([Account].self, from: data) else { return nil }
    let selected = defaults.string(forKey: "selectedAccountID").flatMap(UUID.init(uuidString:))
    return (accounts.first { $0.id == selected } ?? accounts.first)?.address
  }
}
