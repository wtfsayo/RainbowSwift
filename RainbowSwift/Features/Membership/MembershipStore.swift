// Port of src/features/rnbw-membership/stores/derived/useMembershipTierInfo.ts
import Foundation
import Observation

enum MembershipTierLevel: String {
  case basic = "STAKING_TIER_LEVEL_BASIC"
  case silver = "STAKING_TIER_LEVEL_SILVER"
  case gold = "STAKING_TIER_LEVEL_GOLD"
  case diamond = "STAKING_TIER_LEVEL_DIAMOND"
  case black = "STAKING_TIER_LEVEL_BLACK"
}

struct MembershipTier: Decodable, Identifiable {
  let level: String
  let name: String
  let minStakeAmount: String
  let cashbackBps: Int
  var id: String { level }
  var appearance: MembershipTierLevel { MembershipTierLevel(rawValue: level) ?? .basic }

  static let fallback: [MembershipTier] = [
    .init(level: MembershipTierLevel.basic.rawValue, name: "Basic", minStakeAmount: "0", cashbackBps: 1000),
    .init(level: MembershipTierLevel.silver.rawValue, name: "Silver", minStakeAmount: "5000000000000000000000", cashbackBps: 2500),
    .init(level: MembershipTierLevel.gold.rawValue, name: "Gold", minStakeAmount: "10000000000000000000000", cashbackBps: 5000),
    .init(level: MembershipTierLevel.diamond.rawValue, name: "Diamond", minStakeAmount: "15000000000000000000000", cashbackBps: 7500),
    .init(level: MembershipTierLevel.black.rawValue, name: "Black", minStakeAmount: "20000000000000000000000", cashbackBps: 10000),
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
  let poolShares: String?
  let stakedValueInCurrency: String
  let tier: MembershipTier
}


// useRnbwStakingBalance.ts:18-20, useRnbwStakingEarnings.ts:18-20, and
// useMembershipTierInfo.ts:23-25 derive defaults without replacing missing position data.
@MainActor @Observable
final class MembershipStore {
  private(set) var position: MembershipPosition?
  var rewards: RewardsBalance? { rewardsStore.balance }
  private(set) var airdrop: RnbwAirdropResponse.Result?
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
    do {
      let response: MembershipPosition = try await RnbwClient(platform: client).position(address: address, currency: currency)
      guard generation == requestGeneration else { return }
      position = response
    } catch {
      guard generation == requestGeneration else { return }
      self.error = error
    }
    isLoading = false
    await rewardsStore.load(address: address, currency: currency)
    guard generation == requestGeneration else { return }
    if let error = rewardsStore.error { self.error = error }
    do {
      let response = try await RnbwClient(platform: client).airdrop(address: address, currency: currency)
      guard generation == requestGeneration else { return }
      airdrop = response
    } catch {
      guard generation == requestGeneration else { return }
      self.error = error
    }
    if generation == requestGeneration { isLoading = false }
  }
}
