import Foundation
import Observation

@MainActor @Observable final class WalletPinStore {
  static let shared = WalletPinStore()
  private static let key = "pinnedWallets"
  private struct Saved: Codable {
    var pinnedAddresses: [String] = []
    var unpinnedAddresses: [String] = []
    var hasShownEditHintTooltip = false
    var hasAutoPinnedAddresses = false
  }
  private(set) var pinnedAddresses: [String]
  private(set) var unpinnedAddresses: [String]
  private(set) var hasAutoPinnedAddresses: Bool
  private var hasShownEditHintTooltip: Bool
  private var loading = false

  private init() {
    let saved = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    pinnedAddresses = saved.pinnedAddresses
    unpinnedAddresses = saved.unpinnedAddresses
    hasAutoPinnedAddresses = saved.hasAutoPinnedAddresses
    hasShownEditHintTooltip = saved.hasShownEditHintTooltip
  }

  func pin(_ address: String) {
    guard pinnedAddresses.count < 6, !pinnedAddresses.contains(address) else { return }
    pinnedAddresses.append(address)
    persist()
  }

  func unpin(_ address: String) {
    guard pinnedAddresses.contains(address) else { return }
    pinnedAddresses.removeAll { $0 == address }
    unpinnedAddresses.insert(address, at: 0)
    persist()
  }

  func reorderPinned(_ addresses: [String]) {
    pinnedAddresses = addresses
    hasAutoPinnedAddresses = true
    persist()
  }

  func reorderUnpinned(_ addresses: [String]) {
    unpinnedAddresses = addresses
    persist()
  }

  func autoPin(wallets: [Account]) async {
    guard !loading, !hasAutoPinnedAddresses, pinnedAddresses.isEmpty else { return }
    let eligible = wallets.filter { !$0.isReadOnly }
    guard !eligible.isEmpty, let url = URL(string: Env.addysBaseURL + "/summary") else { return }
    loading = true
    defer { loading = false }
    var request = URLRequest(url: url, timeoutInterval: 30)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.addysAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try? JSONSerialization.data(withJSONObject: [
      "currency": NativeCurrency.selected.code, "addresses": wallets.map(\.address), "enableThirdParty": true
    ])
    guard let (data, response) = try? await URLSession.shared.data(for: request),
          let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let payload = root["data"] as? [String: Any], let entries = payload["addresses"] as? [String: Any],
          !hasAutoPinnedAddresses, pinnedAddresses.isEmpty else { return }
    func count(_ account: Account) -> Int {
      let entry = entries[account.address.lowercased()] as? [String: Any]
      let meta = entry?["meta"] as? [String: Any]
      let rainbow = meta?["rainbow"] as? [String: Any]
      return rainbow?["transactions"] as? Int ?? 0
    }
    let ranked = eligible.enumerated().sorted {
      let lhs = count($0.element), rhs = count($1.element)
      return lhs == rhs ? $0.offset < $1.offset : lhs > rhs
    }
    reorderPinned(ranked.prefix(6).map { $0.element.address })
  }

  private func persist() {
    let saved = Saved(pinnedAddresses: pinnedAddresses, unpinnedAddresses: unpinnedAddresses,
                      hasShownEditHintTooltip: hasShownEditHintTooltip, hasAutoPinnedAddresses: hasAutoPinnedAddresses)
    if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: Self.key) }
  }
}
