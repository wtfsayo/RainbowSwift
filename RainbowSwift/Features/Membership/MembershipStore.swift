// Port of src/features/rnbw-membership/stores/derived/useMembershipTierInfo.ts
import Foundation
import Observation

struct MembershipTier: Decodable, Identifiable {
  let level: String
  let name: String
  let minStakeAmount: String
  let cashbackBps: Int
  var id: String { level }

  static let fallback: [MembershipTier] = [
    .init(level: "STAKING_TIER_LEVEL_BASIC", name: "Basic", minStakeAmount: "0", cashbackBps: 1000),
    .init(level: "STAKING_TIER_LEVEL_SILVER", name: "Silver", minStakeAmount: "5000000000000000000000", cashbackBps: 2500),
    .init(level: "STAKING_TIER_LEVEL_GOLD", name: "Gold", minStakeAmount: "10000000000000000000000", cashbackBps: 5000),
    .init(level: "STAKING_TIER_LEVEL_DIAMOND", name: "Diamond", minStakeAmount: "15000000000000000000000", cashbackBps: 7500),
    .init(level: "STAKING_TIER_LEVEL_BLACK", name: "Black", minStakeAmount: "20000000000000000000000", cashbackBps: 10000),
  ]
}

struct MembershipPosition: Decodable {
  struct Pnl: Decodable {
    let totalCashbackReceived: String
    let exchangeRateGain: String
  }
  let allTiers: [MembershipTier]
  let decimals: Int
  let hasPosition: Bool
  let pnl: Pnl
  let stakedRnbw: String
  let stakedValueInCurrency: String
  let tier: MembershipTier
}

struct MembershipAirdrop: Decodable {
  struct Amount: Decodable {
    let amountInDecimal: String
    let amountInWei: String
    let value: String
  }
  let airdropped: Amount
  let available: Amount
  let rnbwPrice: String
  let message: String?
}

private struct MembershipResponse<T: Decodable>: Decodable { let result: T }

// useRnbwStakingBalance.ts:18-20, useRnbwStakingEarnings.ts:18-20, and
// useMembershipTierInfo.ts:23-25 derive defaults without replacing missing position data.
@MainActor @Observable
final class MembershipStore {
  private(set) var position: MembershipPosition?
  var rewards: RewardsBalance? { rewardsStore.balance }
  private(set) var airdrop: MembershipAirdrop?
  private(set) var error: Error?
  private(set) var isLoading = false
  private var generation = 0
  private var loadedAddress: String?
  private let client: PlatformClient
  private let rewardsStore: RewardsStore

  init(client: PlatformClient = PlatformClient()) {
    self.client = client
    self.rewardsStore = RewardsStore(client: client)
  }

  var tiers: [MembershipTier] { position?.allTiers.isEmpty == false ? position!.allTiers : MembershipTier.fallback }
  var tierIndex: Int { tiers.firstIndex(where: { $0.level == position?.tier.level }) ?? 0 }
  var tier: MembershipTier { tiers[tierIndex] }
  var progress: Double {
    guard tierIndex + 1 < tiers.count else { return 1 }
    let staked = Decimal(string: position?.stakedRnbw ?? "0") ?? 0
    let lower = Decimal(string: tier.minStakeAmount) ?? 0
    let upper = Decimal(string: tiers[tierIndex + 1].minStakeAmount) ?? lower
    guard upper > lower else { return 0 }
    return min(1, max(0, NSDecimalNumber(decimal: (staked - lower) / (upper - lower)).doubleValue))
  }
  var nextStake: Decimal {
    guard tierIndex + 1 < tiers.count else { return 0 }
    return max(0, (Decimal(string: tiers[tierIndex + 1].minStakeAmount) ?? 0) - (Decimal(string: position?.stakedRnbw ?? "0") ?? 0)) / Decimal(string: "1000000000000000000")!
  }

  func load(address: String, currency: String = "usd") async {
    rewardsStore.select(address: address, currency: currency)
    if loadedAddress?.lowercased() != address.lowercased() {
      position = nil
      airdrop = nil
      loadedAddress = address
    }
    generation += 1
    let requestGeneration = generation
    isLoading = true
    error = nil
    let common = [URLQueryItem(name: "walletAddress", value: address), URLQueryItem(name: "currency", value: currency)]
    let base = common + [URLQueryItem(name: "chainId", value: "8453")]
    do {
      let response: MembershipResponse<MembershipPosition> = try await client.get("/staking/GetStakingPosition", query: base + [URLQueryItem(name: "includeTiers", value: "true")])
      guard generation == requestGeneration else { return }
      position = response.result
    } catch {
      guard generation == requestGeneration else { return }
      self.error = error
    }
    isLoading = false
    await rewardsStore.load(address: address, currency: currency)
    guard generation == requestGeneration else { return }
    if let error = rewardsStore.error { self.error = error }
    do {
      let response: MembershipResponse<MembershipAirdrop> = try await client.get("/rewards/GetAirdropBalance", query: common)
      guard generation == requestGeneration else { return }
      airdrop = response.result
    } catch {
      guard generation == requestGeneration else { return }
      self.error = error
    }
    if generation == requestGeneration { isLoading = false }
  }
}
