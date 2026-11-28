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
  @MainActor static func sign(address: String, message: @escaping () throws -> String, ledger: Bool) async throws -> String {
    let prepare = {
      let text = try message()
      guard !text.isEmpty else { throw URLError(.badServerResponse) }
      guard try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
      return Data(text.utf8)
    }
    let signature: String
    if ledger {
      signature = try await WalletService.shared.signPersonalMessageAfterLedgerConnection(prepare)
    } else {
      signature = try await WalletService.shared.signPersonalMessage(prepare())
    }
    guard try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
    return signature
  }

  static func submit(address: String, signature: String, currency: String) async throws {
    let client = PlatformClient()
    let response: AirdropClaimResponse = try await client.post("/rewards/ClaimAirdrop", body: [
      "walletAddress": address, "messageSigned": signature, "currency": currency,
    ])
    let claim = response.result
    guard !claim.claimId.isEmpty else { throw URLError(.badServerResponse) }
    _ = try await RnbwClaimPolling.wait {
      let response: AirdropClaimResponse = try await client.get("/rewards/GetAirdropClaimStatus", query: [
        URLQueryItem(name: "claimId", value: claim.claimId),
        URLQueryItem(name: "walletAddress", value: address),
        URLQueryItem(name: "chainId", value: String(StakingStore.chainID)),
        URLQueryItem(name: "currency", value: currency),
      ])
      return (response.result, response.result.status)
    }
  }
}
