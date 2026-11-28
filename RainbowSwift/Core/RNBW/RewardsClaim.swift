// Port of src/features/rnbw-rewards/utils/claimRewards.ts
import Foundation

enum RewardsClaim {
  struct Prepared {
    let address: String
    let intentID: String
    let signature: String
  }

  static func prepare(address: String) async throws -> Prepared {
    let client = PlatformClient()
    let intentResponse: RewardsResponse<ClaimIntent> = try await client.get("/rewards/GetClaimIntent", query: [
      URLQueryItem(name: "walletAddress", value: address), URLQueryItem(name: "chainId", value: String(StakingStore.chainID)),
    ])
    let intent = intentResponse.result
    guard !intent.intentId.isEmpty, intent.intent.domain.chainId == String(StakingStore.chainID),
          intent.intent.message.wallet.lowercased() == address.lowercased(),
          try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
    let typed = TypedIntent(types: intent.intent.types, primaryType: intent.intent.domainPrimaryType,
                            domain: .init(name: intent.intent.domain.name, version: intent.intent.domain.version,
                                          chainId: StakingStore.chainID, verifyingContract: intent.intent.domain.verifyingContract),
                            message: intent.intent.message)
    let json = try JSONEncoder().encode(typed)
    guard let jsonString = String(data: json, encoding: .utf8) else { throw URLError(.cannotDecodeContentData) }
    let signature = try await WalletService.shared.signTypedData(jsonString)
    guard try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
    return Prepared(address: address, intentID: intent.intentId, signature: signature)
  }

  @discardableResult static func submit(prepared: Prepared, currency: String) async throws -> ClaimResult {
    try await execute(prepared: prepared, currency: currency, endpoint: "/rewards/ClaimRewards", statusEndpoint: "/rewards/GetClaimStatus")
  }

  @discardableResult static func stakeRewards(address: String, currency: String) async throws -> ClaimResult {
    try await execute(prepared: prepare(address: address), currency: currency, endpoint: "/staking/StakeRewards", statusEndpoint: "/staking/GetStakeStatus")
  }

  private static func execute(prepared: Prepared, currency: String, endpoint: String, statusEndpoint: String) async throws -> ClaimResult {
    let client = PlatformClient()
    let address = prepared.address
    guard try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
    let response: RewardsResponse<ClaimResult> = try await client.post(endpoint, body: [
      "chainId": String(StakingStore.chainID), "currency": currency, "walletAddress": address,
      "intentId": prepared.intentID, "intentSignature": prepared.signature,
    ])
    let claim = response.result
    guard !claim.claimId.isEmpty else { throw URLError(.badServerResponse) }
    return try await RnbwClaimPolling.wait {
      let status: RewardsResponse<ClaimResult> = try await client.get(statusEndpoint, query: [
        URLQueryItem(name: "claimId", value: claim.claimId), URLQueryItem(name: "walletAddress", value: address),
        URLQueryItem(name: "chainId", value: String(StakingStore.chainID)), URLQueryItem(name: "currency", value: currency),
      ])
      return (status.result, status.result.status)
    }
  }
}

struct ClaimResult: Decodable {
  let claimId: String
  let status: String
  let claimedRnbw: String?
  let decimals: Int?
}

private struct ClaimIntent: Decodable {
  struct Intent: Decodable {
    struct Domain: Decodable {
      let chainId: String
      let name: String
      let verifyingContract: String
      let version: String
    }
    let domain: Domain
    let domainPrimaryType: String
    let message: TypedIntent.Message
    let types: [String: [TypedIntent.Field]]
  }
  let intent: Intent
  let intentId: String
}

private struct TypedIntent: Encodable {
  struct Field: Codable { let name: String; let type: String }
  struct Domain: Encodable { let name: String; let version: String; let chainId: Int; let verifyingContract: String }
  struct Message: Codable { let expiry: String; let nonce: String; let wallet: String }
  let types: [String: [Field]]
  let primaryType: String
  let domain: Domain
  let message: Message
}
