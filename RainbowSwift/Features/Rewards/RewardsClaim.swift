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
      URLQueryItem(name: "walletAddress", value: address), URLQueryItem(name: "chainId", value: "8453"),
    ])
    let intent = intentResponse.result
    guard !intent.intentId.isEmpty, intent.intent.domain.chainId == "8453",
          intent.intent.message.wallet.lowercased() == address.lowercased(),
          try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
    let typed = TypedIntent(types: intent.intent.types, primaryType: intent.intent.domainPrimaryType,
                            domain: .init(name: intent.intent.domain.name, version: intent.intent.domain.version,
                                          chainId: 8453, verifyingContract: intent.intent.domain.verifyingContract),
                            message: intent.intent.message)
    let json = try JSONEncoder().encode(typed)
    guard let jsonString = String(data: json, encoding: .utf8) else { throw URLError(.cannotDecodeContentData) }
    let signature = try await WalletService.shared.signTypedData(jsonString)
    guard try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
    return Prepared(address: address, intentID: intent.intentId, signature: signature)
  }

  @discardableResult static func submit(address: String, currency: String, toStaking: Bool = false) async throws -> ClaimResult {
    try await submit(prepared: prepare(address: address), currency: currency, toStaking: toStaking)
  }

  @discardableResult static func submit(prepared: Prepared, currency: String, toStaking: Bool = false) async throws -> ClaimResult {
    let client = PlatformClient()
    let address = prepared.address
    guard try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
    guard !client.apiKey.isEmpty else { throw PlatformAPIError.missingKey }
    let endpoint = toStaking ? "/v1/staking/StakeRewards" : "/v1/rewards/ClaimRewards"
    guard let url = URL(string: client.baseURL + endpoint) else { throw PlatformAPIError.badURL }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(client.apiKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["chainId": "8453", "currency": currency,
      "walletAddress": address, "intentId": prepared.intentID, "intentSignature": prepared.signature])
    let (data, response) = try await client.session.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
    let claim = try JSONDecoder().decode(RewardsResponse<ClaimResult>.self, from: data).result
    guard !claim.claimId.isEmpty else { throw URLError(.badServerResponse) }
    let start = Date()
    while true {
      let status: RewardsResponse<ClaimResult> = try await client.get(toStaking ? "/staking/GetStakeStatus" : "/rewards/GetClaimStatus", query: [
        URLQueryItem(name: "claimId", value: claim.claimId), URLQueryItem(name: "walletAddress", value: address),
        URLQueryItem(name: "chainId", value: "8453"), URLQueryItem(name: "currency", value: currency),
      ])
      switch status.result.status {
      case "CLAIM_STATUS_CONFIRMED": return status.result
      case "CLAIM_STATUS_PENDING", "CLAIM_STATUS_UNSPECIFIED":
        guard Date().timeIntervalSince(start) <= 60 else { throw URLError(.timedOut) }
        try await Task.sleep(for: .seconds(1))
      default: throw URLError(.badServerResponse)
      }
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
