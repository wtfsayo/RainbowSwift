// Port of src/features/rnbw-rewards/utils/claimAirdrop.ts
import Foundation

private struct AirdropClaimResponse: Decodable {
  struct Result: Decodable {
    let claimId: String
    let status: String
  }
  let result: Result
}

enum RnbwAirdropClaim {
  static func submit(address: String, signature: String, currency: String) async throws {
    let client = PlatformClient()
    guard !client.apiKey.isEmpty else { throw PlatformAPIError.missingKey }
    guard let url = URL(string: client.baseURL + "/v1/rewards/ClaimAirdrop") else { throw PlatformAPIError.badURL }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(client.apiKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["walletAddress": address, "messageSigned": signature, "currency": currency])
    let (data, response) = try await client.session.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
    let claim = try JSONDecoder().decode(AirdropClaimResponse.self, from: data).result
    guard !claim.claimId.isEmpty else { throw URLError(.badServerResponse) }
    let start = Date()
    while true {
      let response: AirdropClaimResponse = try await client.get("/rewards/GetAirdropClaimStatus", query: [
        URLQueryItem(name: "claimId", value: claim.claimId),
        URLQueryItem(name: "walletAddress", value: address),
        URLQueryItem(name: "chainId", value: "8453"),
        URLQueryItem(name: "currency", value: currency),
      ])
      switch response.result.status {
      case "CLAIM_STATUS_CONFIRMED": return
      case "CLAIM_STATUS_PENDING", "CLAIM_STATUS_UNSPECIFIED":
        guard Date().timeIntervalSince(start) <= 60 else { throw URLError(.timedOut) }
        try await Task.sleep(for: .seconds(1))
      default: throw URLError(.badServerResponse)
      }
    }
  }
}
