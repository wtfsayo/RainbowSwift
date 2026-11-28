// Port of src/raps/atomicSwapPreparation.ts
// :43-90 and actions/unlock.ts:24-30,64-91,156-185.
import Foundation

enum SwapAtomicCalls {
  static func prepare(_ quote: SwapQuote, owner: String, network: TransferNetwork) async throws -> [RelayCall] {
    guard quote.chainId == network.chainID, quote.from.lowercased() == owner.lowercased() else {
      throw SwapExecutionError.invalidQuote
    }
    let swap = try SwapSigner.prepare(quote)
    var calls: [RelayCall] = []
    if quote.sellTokenAddress.lowercased() != SwapSigner.native && quote.swapType != "wrap" && quote.swapType != "unwrap" {
      guard let spender = quote.allowanceTarget, AddressValidation.looksLikeAddress(spender),
            quote.swapType == "cross-chain" || spender.lowercased() == swap.to.lowercased(),
            let spenderBytes = Data(hexString: String(spender.dropFirst(2))), spenderBytes.count == 20,
            AddressValidation.looksLikeAddress(owner),
            !quote.sellAmount.isEmpty, quote.sellAmount.allSatisfy({ $0 >= "0" && $0 <= "9" }) else {
        throw SwapExecutionError.invalidQuote
      }
      let amount = Data.bigEndianDecimal(quote.sellAmount)
      guard amount.count <= 32 else { throw SwapExecutionError.invalidQuote }
      let amountWord = Data(repeating: 0, count: 32 - amount.count) + amount
      let ownerWord = String(repeating: "0", count: 24) + owner.dropFirst(2).lowercased()
      let spenderWord = String(repeating: "0", count: 24) + spender.dropFirst(2).lowercased()
      let response = try? await network.rpc.ethCall(to: quote.sellTokenAddress, data: "0xdd62ed3e" + ownerWord + spenderWord)
      let allowance = response.flatMap { Data(hexString: $0.hasPrefix("0x") ? String($0.dropFirst(2)) : $0) }
      let needsApproval: Bool
      if let allowance, allowance.count <= 32 {
        let padded = Data(repeating: 0, count: 32 - allowance.count) + allowance
        needsApproval = padded.lexicographicallyPrecedes(amountWord)
      } else {
        needsApproval = true
      }
      if needsApproval {
        let data = Data([0x09, 0x5e, 0xa7, 0xb3]) + Data(repeating: 0, count: 12) + spenderBytes + amountWord
        calls.append(RelayCall(to: quote.sellTokenAddress, value: "0x0", data: "0x" + data.hexString))
      }
    }
    let value: String
    if swap.value.hasPrefix("0x") {
      value = swap.value
    } else {
      guard !swap.value.isEmpty, swap.value.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { throw SwapExecutionError.invalidQuote }
      let bytes = Data.bigEndianDecimal(swap.value)
      guard bytes.count <= 32 else { throw SwapExecutionError.invalidQuote }
      let hex = bytes.hexString.drop(while: { $0 == "0" })
      value = "0x" + (hex.isEmpty ? "0" : String(hex))
    }
    calls.append(RelayCall(to: swap.to, value: value, data: "0x" + swap.data.hexString))
    return calls
  }
}
