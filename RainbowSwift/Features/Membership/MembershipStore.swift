// Port of src/features/rnbw-membership/stores/derived/useMembershipTierInfo.ts
import Foundation
import Observation

private struct MembershipPosition: Decodable {
  let position: StakingPosition

  private enum CodingKeys: String, CodingKey { case allTiers, tier, pnl }

  init(from decoder: Decoder) throws {
    position = try StakingPosition(from: decoder)
    let container = try decoder.container(keyedBy: CodingKeys.self)
    if position.allTiers == nil { _ = try container.decode([MembershipTier].self, forKey: .allTiers) }
    if position.tier == nil { _ = try container.decode(MembershipTier.self, forKey: .tier) }
    if position.pnl == nil { _ = try container.decode(StakingPosition.Pnl.self, forKey: .pnl) }
  }
}




// useRnbwStakingBalance.ts:18-20, useRnbwStakingEarnings.ts:18-20, and
// useMembershipTierInfo.ts:23-25 derive defaults without replacing missing position data.
@MainActor @Observable
final class MembershipStore {
  private(set) var position: StakingPosition?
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

  var tiers: [MembershipTier] {
    guard let tiers = position?.allTiers, !tiers.isEmpty else { return MembershipTier.fallback }
    return tiers
  }
  var tierIndex: Int { tiers.firstIndex(where: { $0.level == position?.tier?.level }) ?? 0 }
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
      position = response.position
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
