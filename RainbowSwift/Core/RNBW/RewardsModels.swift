import Foundation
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
