// Port of src/raps/atomicSwapPreparation.ts
// :43-90 and actions/unlock.ts:24-30,64-91,156-185.
import Foundation

struct SwapApproval {
  let spender: String
  let amount: Data
  private let spenderBytes: Data

  init(quote: SwapQuote, swap: SwapSigner.Call) throws {
    guard let spender = quote.allowanceTarget, AddressValidation.looksLikeAddress(spender),
          quote.swapType == "cross-chain" || spender.lowercased() == swap.to.lowercased(),
          let spenderBytes = Data(hexString: String(spender.dropFirst(2))), spenderBytes.count == 20,
          !quote.sellAmount.isEmpty, quote.sellAmount.allSatisfy({ $0 >= "0" && $0 <= "9" }) else {
      throw SwapExecutionError.invalidQuote
    }
    let bytes = Data.bigEndianDecimal(quote.sellAmount)
    guard bytes.count <= 32 else { throw SwapExecutionError.invalidQuote }
    self.spender = spender
    self.spenderBytes = spenderBytes
    self.amount = Data(repeating: 0, count: 32 - bytes.count) + bytes
  }

  func allowanceData(owner: String) throws -> String {
    guard AddressValidation.looksLikeAddress(owner),
          let ownerBytes = Data(hexString: String(owner.dropFirst(2))), ownerBytes.count == 20 else {
      throw SwapExecutionError.invalidQuote
    }
    return "0xdd62ed3e" + (Data(repeating: 0, count: 12) + ownerBytes + Data(repeating: 0, count: 12) + spenderBytes).hexString
  }

  func needsApproval(_ allowance: Data) -> Bool {
    let current = allowance.drop(while: { $0 == 0 })
    let required = amount.drop(while: { $0 == 0 })
    return current.count == required.count ? current.lexicographicallyPrecedes(required) : current.count < required.count
  }

  func data(unlimited: Bool) -> Data {
    Data([0x09, 0x5e, 0xa7, 0xb3]) + Data(repeating: 0, count: 12) + spenderBytes +
      (unlimited ? Data(repeating: 0xff, count: 32) : amount)
  }
}

enum SwapAtomicCalls {
  static func prepare(_ quote: SwapQuote, owner: String, network: TransferNetwork) async throws -> [RelayCall] {
    guard quote.chainId == network.chainID, quote.from.lowercased() == owner.lowercased() else {
      throw SwapExecutionError.invalidQuote
    }
    let swap = try SwapSigner.prepare(quote)
    var calls: [RelayCall] = []
    if quote.sellTokenAddress.lowercased() != SwapSigner.native && quote.swapType != "wrap" && quote.swapType != "unwrap" {
      let approval = try SwapApproval(quote: quote, swap: swap)
      let allowanceData = try approval.allowanceData(owner: owner)
      // RN raps/actions/unlock.ts:43-52,80-86 treats an unavailable allowance as needing approval.
      let response = try? await network.rpc.ethCall(to: quote.sellTokenAddress, data: allowanceData)
      let allowance = response.flatMap { Data(hexString: $0.hasPrefix("0x") ? String($0.dropFirst(2)) : $0) }
      let needsApproval: Bool
      if let allowance, allowance.count <= 32 {
        needsApproval = approval.needsApproval(allowance)
      } else {
        needsApproval = true
      }
      if needsApproval {
        let data = approval.data(unlimited: false)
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
