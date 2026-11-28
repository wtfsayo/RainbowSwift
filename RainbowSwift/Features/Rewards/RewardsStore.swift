// Port of src/features/rnbw-rewards/stores/rewardsBalanceStore.ts
import Foundation
import Observation

extension Preference where Value == Bool {
  static var dismissedRnbwFeatureCard: Self { Self(key: "dismissed-rnbw-feature-card", defaultValue: false) }
  static func rewardsAirdropFlow(_ address: String) -> Self {
    Self(key: "rnbwRewardsAirdropFlow." + address.lowercased(), defaultValue: false)
  }
}

struct RewardsResponse<Value: Decodable>: Decodable {
  let result: Value
}

struct RewardsBalance: Codable {
  let claimableRnbw: String
  let claimableValueInCurrency: String
  let decimals: Int
  let hasPendingClaim: Bool

  var hasClaimableRewards: Bool { claimableRnbw != "0" }
  var tokenAmount: String {
    let amount = AmountFormatting.decimalAmount(raw: claimableRnbw, decimals: decimals) ?? 0
    if amount == 0 { return "0" }
    if amount < Decimal(string: "0.01")! { return "<0.01" }
    return RnbwFormatting.amount(amount)
  }
}

struct RewardsEstimate: Decodable {
  let decimals: Int
  let eligible: Bool
  let rejectionDetails: String
  let rejectionReason: String
  let rewardRnbw: String
  let rewardsValueInCurrency: String
  let rnbwTokenPriceInCurrency: String
}

struct RewardsEstimatePayload: Encodable {
  struct Token: Encodable {
    let address: String
    let chainId: String
  }
  struct Swap: Encodable {
    let feeRaw: String
    let feeToken: Token
    let feeTokenDecimals: Int
    let inputToken: Token
    let outputToken: Token
    let targetRouter: String
  }
  let currency: String
  let walletAddress: String
  let swap: Swap
}

@MainActor @Observable
private final class RewardsBalanceCache {
  var balances: [String: RewardsBalance] = [:]
}

@MainActor @Observable
final class RewardsStore {
  private static let sharedBalances = RewardsBalanceCache()
  var balance: RewardsBalance? {
    guard let cacheKey else { return nil }
    return Self.sharedBalances.balances[cacheKey]
  }
  private(set) var error: Error?
  private(set) var isLoading = false
  private var generation = 0
  private let client: PlatformClient
  private var cacheKey: String?

  init(client: PlatformClient = PlatformClient()) {
    self.client = client
    if let address = WalletDataCache.selectedAddress { restore(address: address, currency: NativeCurrency.selected.code) }
  }

  func select(address: String, currency: String) {
    let key = address.lowercased() + "|" + currency.lowercased()
    if cacheKey != key {
      generation += 1
      restore(address: address, currency: currency)
      error = nil
      isLoading = false
    }
  }

  func load(address: String, currency: String) async {
    select(address: address, currency: currency)
    generation += 1
    let current = generation
    let key = address.lowercased() + "|" + currency.lowercased()
    error = nil
    isLoading = balance == nil
    do {
      let response = try await RnbwClient(platform: client).rewards(address: address, currency: currency)
      guard current == generation else { return }
      Self.sharedBalances.balances[key] = response
      WalletDataCache.save(response, name: "rewards", address: address, currency: currency, version: 1)
    } catch {
      guard current == generation else { return }
      self.error = error
    }
    if current == generation { isLoading = false }
  }

  static func cachedBalance(address: String, currency: String) -> RewardsBalance? {
    let key = address.lowercased() + "|" + currency.lowercased()
    return sharedBalances.balances[key]
      ?? WalletDataCache.load(RewardsBalance.self, name: "rewards", address: address, currency: currency, version: 1)
  }

  private func restore(address: String, currency: String) {
    let key = address.lowercased() + "|" + currency.lowercased()
    cacheKey = key
    if Self.sharedBalances.balances[key] == nil,
       let cached = Self.cachedBalance(address: address, currency: currency) {
      Self.sharedBalances.balances[key] = cached
    }
  }

  func estimate(_ payload: RewardsEstimatePayload) async throws -> RewardsEstimate {
    try await RnbwClient(platform: client).estimate(payload)
  }
}
