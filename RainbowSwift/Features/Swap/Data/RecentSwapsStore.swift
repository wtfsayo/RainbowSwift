// Port of src/state/swaps/swapsStore.ts
import Foundation
import Observation

@MainActor @Observable final class RecentSwapsStore {
  static let shared = RecentSwapsStore()
  private(set) var byChain: [Int: [DiscoverToken]]

  private init() {
    byChain = Preference<Data?>.recentSwaps.value.flatMap {
      try? JSONDecoder().decode([Int: [DiscoverToken]].self, from: $0)
    } ?? [:]
  }

  func record(_ asset: WalletAsset) {
    let token = DiscoverToken(asset)
    var items = byChain[asset.chainId] ?? []
    items.removeAll { $0.id == token.id }
    items.insert(token, at: 0)
    byChain[asset.chainId] = Array(items.prefix(3))
    if let data = try? JSONEncoder().encode(byChain) { Preference<Data?>.recentSwaps.set(data) }
  }
}
