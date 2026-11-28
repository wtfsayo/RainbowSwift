// Port of src/state/swaps/swapsStore.ts
import Foundation
import Observation

@MainActor @Observable final class RecentSwapsStore {
  static let shared = RecentSwapsStore()
  private static let key = "recentSwaps"
  private(set) var byChain: [Int: [DiscoverToken]]

  private init() {
    byChain = UserDefaults.standard.data(forKey: Self.key).flatMap {
      try? JSONDecoder().decode([Int: [DiscoverToken]].self, from: $0)
    } ?? [:]
  }

  func record(_ asset: WalletAsset) {
    let token = DiscoverToken(asset)
    var items = byChain[asset.chainId] ?? []
    items.removeAll { $0.id == token.id }
    items.insert(token, at: 0)
    byChain[asset.chainId] = Array(items.prefix(3))
    if let data = try? JSONEncoder().encode(byChain) { UserDefaults.standard.set(data, forKey: Self.key) }
  }
}
