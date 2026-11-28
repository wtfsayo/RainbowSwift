import Foundation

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
