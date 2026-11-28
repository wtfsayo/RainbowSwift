// Port of src/state/swaps/swapsStore.ts
import Foundation
import Observation

extension Preference where Value == Data? {
  static var recentSwaps: Self { Self(key: "recentSwaps", defaultValue: nil) }
}

extension Preference where Value == Int {
  static var preferredSwapNetwork: Self { Self(key: "swaps.preferredNetwork", defaultValue: 0) }
}

extension Preference where Value == Bool {
  static var swapDegenMode: Self { Self(key: "swaps.degenMode", defaultValue: true) }
}

enum SwapRefreshPolicy {
  static let interval: TimeInterval = 12
}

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
