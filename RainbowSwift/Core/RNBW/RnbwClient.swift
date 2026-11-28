import Foundation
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

struct RnbwAirdropResponse: Decodable {
  struct Balance: Decodable {
    let amountInDecimal: String
    let amountInWei: String
    let value: String
  }
  struct Result: Decodable {
    let airdropped: Balance
    let available: Balance
    let rnbwPrice: String
    let message: String?
  }
  let result: Result
}

struct RnbwClient {
  let platform: PlatformClient
  init(platform: PlatformClient = PlatformClient()) { self.platform = platform }

  func airdrop(address: String, currency: String) async throws -> RnbwAirdropResponse.Result {
    let response: RnbwAirdropResponse = try await platform.get("/rewards/GetAirdropBalance", query: [
      URLQueryItem(name: "walletAddress", value: address), URLQueryItem(name: "currency", value: currency),
    ])
    return response.result
  }

  func rewards(address: String, currency: String) async throws -> RewardsBalance {
    let response: RewardsResponse<RewardsBalance> = try await platform.get("/rewards/GetRewardsBalance", query: [
      URLQueryItem(name: "walletAddress", value: address), URLQueryItem(name: "chainId", value: String(StakingStore.chainID)),
      URLQueryItem(name: "currency", value: currency),
    ])
    return response.result
  }

  func position<T: Decodable>(address: String, currency: String) async throws -> T {
    let response: RewardsResponse<T> = try await platform.get("/staking/GetStakingPosition", query: [
      URLQueryItem(name: "walletAddress", value: address), URLQueryItem(name: "currency", value: currency),
      URLQueryItem(name: "chainId", value: String(StakingStore.chainID)), URLQueryItem(name: "includeTiers", value: "true"),
    ])
    return response.result
  }

  func estimate(_ payload: RewardsEstimatePayload) async throws -> RewardsEstimate {
    let response: RewardsResponse<RewardsEstimate> = try await platform.post("/rewards/EstimateReward", body: payload)
    return response.result
  }
}
