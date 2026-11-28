import Foundation
struct TransferFeeHistory {
  let baseFee: Decimal
  let priorities: [Decimal]
}

extension EthereumRPC {
  func transferFeeHistory() async throws -> TransferFeeHistory {
    struct History: Decodable {
      let baseFeePerGas: [String]
      let reward: [[String]]
    }
    async let history: History = call("eth_feeHistory", ["0x1", "latest", [10, 50, 90]])
    async let suggested = quantity("eth_maxPriorityFeePerGas", [String]())
    let (result, fallback) = try await (history, suggested)
    guard let last = result.baseFeePerGas.last, let base = Decimal(hexQuantity: last),
          let rewards = result.reward.last, rewards.count == 3 else { throw RPCError.badResponse }
    let priorities = try rewards.map { value -> Decimal in
      guard let parsed = Decimal(hexQuantity: value) else { throw RPCError.badResponse }
      return parsed > 0 ? parsed : fallback
    }
    return TransferFeeHistory(baseFee: base, priorities: priorities)
  }
}
