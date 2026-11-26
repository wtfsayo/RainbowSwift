import Foundation
import WalletCore

enum SwapSigner {
  static let native = "0xeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"
  static let router = "0x00000000009726632680fb29d3f7a9734e3010e2"
  static let mainnetFallback = "0x68b3465833fb72a70ecdf485e0e4c7bd8665fc45"

  struct Call {
    let to: String
    let value: String
    let data: Data
  }

  struct Broadcast {
    let hash: String
    let nonce: Int
    let gasLimit: Int
    let fee: TransferSigner.Fee
    let call: Call
  }

  static func prepare(_ quote: SwapQuote) throws -> Call {
    guard quote.chainId == 1 else { throw SwapExecutionError.unsupported }
    if quote.swapType == "wrap" {
      return Call(to: quote.buyTokenAddress, value: quote.sellAmount, data: Data([0xd0, 0xe3, 0x0d, 0xb0]))
    }
    if quote.swapType == "unwrap" {
      let fn = EthereumAbiFunction(name: "withdraw")
      _ = fn.addParamUInt256(val: try uint(quote.sellAmount), isOutput: false)
      return Call(to: quote.sellTokenAddress, value: "0", data: EthereumAbi.encode(fn: fn))
    }
    guard let target = quote.to, let hex = quote.data, let data = Data(hexString: hex.hasPrefix("0x") ? String(hex.dropFirst(2)) : hex), let value = quote.value else {
      throw SwapExecutionError.invalidQuote
    }
    if quote.fallback == true {
      guard target.lowercased() == mainnetFallback else { throw SwapExecutionError.invalidQuote }
      return Call(to: target, value: value, data: data)
    }
    let sellNative = quote.sellTokenAddress.lowercased() == native
    let buyNative = quote.buyTokenAddress.lowercased() == native
    guard !sellNative || !buyNative else { throw SwapExecutionError.invalidQuote }
    let fn = EthereumAbiFunction(name: sellNative ? "fillQuoteEthToToken" : buyNative ? "fillQuoteTokenToEth" : "fillQuoteTokenToToken")
    if !sellNative { _ = fn.addParamAddress(val: try address(quote.sellTokenAddress), isOutput: false) }
    if !buyNative { _ = fn.addParamAddress(val: try address(quote.buyTokenAddress), isOutput: false) }
    _ = fn.addParamAddress(val: try address(target), isOutput: false)
    _ = fn.addParamBytes(val: data, isOutput: false)
    if !sellNative { _ = fn.addParamUInt256(val: try uint(quote.sellAmount), isOutput: false) }
    guard let fee = buyNative ? quote.feePercentageBasisPoints : quote.fee else { throw SwapExecutionError.invalidQuote }
    _ = fn.addParamUInt256(val: try uint(fee), isOutput: false)
    return Call(to: router, value: value, data: EthereumAbi.encode(fn: fn))
  }

  static func input(_ call: Call, fee: TransferSigner.Fee, gasLimit: Int, nonce: Int, chainId: Int) throws -> EthereumSigningInput {
    try TransferSigner.contractCallInput(to: call.to, valueWei: call.value, data: call.data, fee: fee,
                                         gasLimit: gasLimit, nonce: nonce, chainId: chainId)
  }

  static func execute(_ quote: SwapQuote, owner: String, network: TransferNetwork = .active, fee: TransferSigner.Fee? = nil, outputAsset: WalletAsset? = nil) async throws -> Broadcast {
    guard network.chainID == 1, network.rpc.endpoint == TransferNetwork.localFork.rpc.endpoint,
          try await network.rpc.chainID() == network.chainID,
          owner.lowercased() == quote.from.lowercased(),
          try WalletService.shared.ethereumAddress().lowercased() == owner.lowercased() else {
      throw SwapExecutionError.unsupported
    }
    let swap = try prepare(quote)
    if quote.sellTokenAddress.lowercased() != native && quote.swapType != "unwrap" {
      guard let spender = quote.allowanceTarget,
            spender.lowercased() == swap.to.lowercased() else { throw SwapExecutionError.invalidQuote }
      let allowance = EthereumAbiFunction(name: "allowance")
      _ = allowance.addParamAddress(val: try address(owner), isOutput: false)
      _ = allowance.addParamAddress(val: try address(spender), isOutput: false)
      let result = try await network.rpc.ethCall(to: quote.sellTokenAddress, data: "0x" + EthereumAbi.encode(fn: allowance).hexString)
      guard let current = Data(hexString: result.hasPrefix("0x") ? String(result.dropFirst(2)) : result) else { throw SwapExecutionError.invalidQuote }
      let needed = try uint(quote.sellAmount)
      if unsignedLess(current, needed) {
        let approve = EthereumAbiFunction(name: "approve")
        _ = approve.addParamAddress(val: try address(spender), isOutput: false)
        _ = approve.addParamUInt256(val: Data(repeating: 0xff, count: 32), isOutput: false)
        let approval = Call(to: quote.sellTokenAddress, value: "0", data: EthereumAbi.encode(fn: approve))
        let approvalResult = try await send(approval, owner: owner, network: network, fee: fee)
        try await waitForReceipt(approvalResult.hash, rpc: network.rpc)
      }
    }
    let result = try await send(swap, owner: owner, network: network, fee: fee)
    if let outputAsset {
      await MainActor.run { RecentSwapsStore.shared.record(outputAsset) }
    }
    return result
  }

  static func waitForReceipt(_ hash: String, rpc: EthereumRPC) async throws {
    for _ in 0..<120 {
      if let receipt = try await rpc.transactionReceipt(hash: hash) {
        guard receipt.status else { throw SwapExecutionError.reverted }
        return
      }
      try await Task.sleep(for: .seconds(1))
    }
    throw SwapExecutionError.receiptTimeout
  }

  private static func send(_ call: Call, owner: String, network: TransferNetwork, fee: TransferSigner.Fee?) async throws -> Broadcast {
    guard try await network.rpc.chainID() == network.chainID else { throw SwapExecutionError.unsupported }
    guard let value = Decimal(string: call.value, locale: Locale(identifier: "en_US_POSIX")) else { throw SwapExecutionError.invalidQuote }
    let gas = try await network.rpc.estimateGas(from: owner, to: call.to, value: value, data: call.data)
    let selectedFee: TransferSigner.Fee
    if let fee {
      selectedFee = fee
    } else {
      selectedFee = .legacy(AmountFormatting.plainString(try await network.rpc.gasPrice()))
    }
    let gasLimit = NSDecimalNumber(decimal: gas).intValue * 12 / 10
    let nonce = try await network.rpc.nonce(address: owner)
    let signed = try input(call, fee: selectedFee, gasLimit: gasLimit, nonce: nonce, chainId: network.chainID)
    let hash = try await network.rpc.sendRawTransaction(signedHex: WalletService.shared.sign(signed))
    return Broadcast(hash: hash, nonce: nonce, gasLimit: gasLimit, fee: selectedFee, call: call)
  }

  private static func address(_ value: String) throws -> Data {
    guard AddressValidation.looksLikeAddress(value), let data = Data(hexString: String(value.dropFirst(2))), data.count == 20 else { throw SwapExecutionError.invalidQuote }
    return data
  }

  private static func uint(_ value: String) throws -> Data {
    guard !value.isEmpty, value.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { throw SwapExecutionError.invalidQuote }
    let bytes = Data.bigEndianDecimal(value)
    guard bytes.count <= 32 else { throw SwapExecutionError.invalidQuote }
    return bytes
  }

  private static func unsignedLess(_ lhs: Data, _ rhs: Data) -> Bool {
    let a = lhs.drop(while: { $0 == 0 })
    let b = rhs.drop(while: { $0 == 0 })
    return a.count == b.count ? a.lexicographicallyPrecedes(b) : a.count < b.count
  }
}

enum SwapExecutionError: LocalizedError {
  case unsupported, invalidQuote, reverted, receiptTimeout
  var errorDescription: String? {
    switch self {
    case .unsupported: return "Swaps can only be executed on the local mainnet fork."
    case .invalidQuote: return "The swap quote is invalid."
    case .reverted: return "The transaction reverted."
    case .receiptTimeout: return "The transaction has not been confirmed."
    }
  }
}
