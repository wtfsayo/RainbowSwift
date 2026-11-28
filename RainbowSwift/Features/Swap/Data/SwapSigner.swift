// Port of src/raps/claimClaimable.ts
import Foundation
import WalletCore

enum SwapSigner {
  static let native = "0xeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"
  static let router = "0x00000000009726632680fb29d3f7a9734e3010e2"
  static let mainnetFallback = "0x68b3465833fb72a70ecdf485e0e4c7bd8665fc45"
  // @rainbow-me/swaps/src/utils/constants.ts:6-19,25-44.
  private static let specialRouters = [7777777: "0xa61550e9ddd2797e16489db09343162be98d9483",
    130: "0x2a0332e28913a06fa924d40a3e2160f763010417",
    2741: "0x10b65e60ae95b2bd68bfcae31e1100369bd01818",
    324: "0x10b65e60ae95b2bd68bfcae31e1100369bd01818",
    100: "0x9188e9b4dabaa1ff4e75092404c223bf69cab9b7"]
  private static let fallbackRouters = [1: mainnetFallback, 42161: mainnetFallback, 10: mainnetFallback, 137: mainnetFallback,
    8453: "0x2626664c2603336e57b271c5c0b26f421741e481", 56: "0xb971ef87ede563556b2ed4b1c0b0019111dd85d2",
    43114: "0xbb00ff08d01d300023c629e8ffffcb65a5a578ce",
    81457: "0x549feb8c9bd4c12ad2ab27022da12492ac452b66", 57073: "0x177778f19e89dd1012bdbe603f144088a95c4b53",
    80094: "0xe301e48f77963d3f7dbd2a4796962bd7f3867fb4", 130: "0x73855d06de49d0fe4a9c42636ba96c62da12ff9c",
    7777777: "0x7de04c96be5159c3b5ceffc82aa176dc81281557", 666666666: "0x9c0df4b950ca19db6fec13ab79ad180a9c15a41e",
    33139: "0xc69dc28924930583024e067b2b3d773018f4eb52"]

  struct Call: Codable {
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

  // Port of src/raps/claimClaimable.ts: claim, unlock, then swap.
  struct SequentialState: Codable {
    let calls: [Call]
    var completed = 0
    var pendingHash: String?
    var pendingSigned: String?
    var pendingBroadcastAttempted: Bool?
    var pendingAccepted: Bool?
    var hashes: [String] = []
  }

  static func prepareSequential(claims: [Call], quote: SwapQuote, owner: String,
                                network: TransferNetwork) async throws -> SequentialState {
    guard !claims.isEmpty, network.chainID == quote.chainId,
          owner.lowercased() == quote.from.lowercased(),
          quote.swapType != "cross-chain" || quote.targets(owner) else { throw SwapExecutionError.invalidQuote }
    let swap = try prepare(quote)
    var calls = claims
    if quote.sellTokenAddress.lowercased() != native && quote.swapType != "unwrap" {
      guard let spender = quote.allowanceTarget, AddressValidation.looksLikeAddress(spender),
            quote.swapType == "cross-chain" || spender.lowercased() == swap.to.lowercased() else {
        throw SwapExecutionError.invalidQuote
      }
      let allowance = EthereumAbiFunction(name: "allowance")
      _ = allowance.addParamAddress(val: try address(owner), isOutput: false)
      _ = allowance.addParamAddress(val: try address(spender), isOutput: false)
      let result = try await network.rpc.ethCall(to: quote.sellTokenAddress, data: "0x" + EthereumAbi.encode(fn: allowance).hexString)
      guard let current = Data(hexString: result.hasPrefix("0x") ? String(result.dropFirst(2)) : result) else {
        throw SwapExecutionError.invalidQuote
      }
      if unsignedLess(current, try uint(quote.sellAmount)) {
        let approve = EthereumAbiFunction(name: "approve")
        _ = approve.addParamAddress(val: try address(spender), isOutput: false)
        _ = approve.addParamUInt256(val: try uint(quote.sellAmount), isOutput: false)
        calls.append(Call(to: quote.sellTokenAddress, value: "0", data: EthereumAbi.encode(fn: approve)))
      }
    }
    calls.append(swap)
    return SequentialState(calls: calls)
  }

  static func executeSequential(_ state: inout SequentialState, owner: String, network: TransferNetwork,
                                onProgress: (SequentialState) -> Void) async throws {
    guard try await network.rpc.chainID() == network.chainID,
          try WalletService.shared.ethereumAddress().lowercased() == owner.lowercased() else {
      throw SwapExecutionError.unsupported
    }
    while state.completed < state.calls.count {
      if state.pendingHash == nil {
        let call = state.calls[state.completed]
        guard let value = Decimal(string: call.value, locale: Locale(identifier: "en_US_POSIX")) else {
          throw SwapExecutionError.invalidQuote
        }
        let gas = try await network.rpc.estimateGas(from: owner, to: call.to, value: value, data: call.data)
        guard gas > 0, gas <= Decimal(Int.max / 2) else { throw SwapExecutionError.invalidQuote }
        let gasLimit = NSDecimalNumber(decimal: gas).intValue * 12 / 10
        let suggestions = try await GasSuggestions.fetch(network: network)
        let maxFee = AmountFormatting.plainString(suggestions.maxFee(for: .fast))
        let fee: TransferSigner.Fee = suggestions.isEIP1559
          ? .eip1559(maxFee: maxFee, priorityFee: AmountFormatting.plainString(suggestions.priority(for: .fast)))
          : .legacy(maxFee)
        let nonce = try await network.rpc.nonce(address: owner)
        let signingInput = try input(call, fee: fee, gasLimit: gasLimit, nonce: nonce, chainId: network.chainID)
        let signed = try await TransferSigner.sign(signingInput)
        guard try await network.rpc.chainID() == network.chainID,
              try WalletService.shared.ethereumAddress().lowercased() == owner.lowercased(),
              let bytes = Data(hexString: signed.hasPrefix("0x") ? String(signed.dropFirst(2)) : signed) else {
          throw SwapExecutionError.unsupported
        }
        let hash = "0x" + Hash.keccak256(data: bytes).hexString
        state.pendingHash = hash
        state.pendingSigned = signed
        state.pendingBroadcastAttempted = false
        state.pendingAccepted = false
        onProgress(state)
      }
      if let hash = state.pendingHash, let signed = state.pendingSigned,
         try await network.rpc.transactionReceipt(hash: hash) == nil {
        guard let bytes = Data(hexString: signed.hasPrefix("0x") ? String(signed.dropFirst(2)) : signed),
              ("0x" + Hash.keccak256(data: bytes).hexString).lowercased() == hash.lowercased() else {
          throw SwapExecutionError.invalidQuote
        }
        let firstAttempt = state.pendingBroadcastAttempted == false && state.pendingAccepted == false
        state.pendingBroadcastAttempted = true
        onProgress(state)
        do {
          let returned = try await network.rpc.sendRawTransaction(signedHex: signed)
          guard returned.lowercased() == hash.lowercased() else { throw RPCError.badResponse }
          state.pendingAccepted = true
          onProgress(state)
        } catch RPCError.node(let message) {
          let reason = message.lowercased()
          if reason.contains("already known") || reason.contains("known transaction") {
            state.pendingAccepted = true
            onProgress(state)
          } else {
            if firstAttempt && isDefinitiveBroadcastRejection(reason) {
              state.pendingHash = nil
              state.pendingSigned = nil
              state.pendingBroadcastAttempted = nil
              state.pendingAccepted = nil
              onProgress(state)
            }
            throw RPCError.node(message)
          }
        }
      }
      guard let hash = state.pendingHash else { throw RPCError.badResponse }
      do {
        try await waitForReceipt(hash, rpc: network.rpc)
      } catch SwapExecutionError.reverted {
        state.pendingHash = nil
        state.pendingSigned = nil
        state.pendingBroadcastAttempted = nil
        state.pendingAccepted = nil
        throw SwapExecutionError.reverted
      }
      state.hashes.append(hash)
      state.completed += 1
      state.pendingHash = nil
      state.pendingSigned = nil
      state.pendingBroadcastAttempted = nil
      state.pendingAccepted = nil
      onProgress(state)
    }
  }

  static func isDefinitiveBroadcastRejection(_ reason: String) -> Bool {
    ["insufficient funds", "intrinsic gas too low", "max fee per gas less than block base fee",
     "fee cap less than block base fee", "transaction underpriced", "exceeds block gas limit",
     "invalid sender", "invalid signature"].contains { reason.contains($0) }
  }

  // Port of @rainbow-me/swaps/src/quotes.ts:843-872.
  static func prepare(_ quote: SwapQuote) throws -> Call {
    let swapRouter = specialRouters[quote.chainId] ?? router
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
    if quote.swapType == "cross-chain" {
      guard AddressValidation.looksLikeAddress(target),
            target.lowercased() != "0x0000000000000000000000000000000000000000" else { throw SwapExecutionError.invalidQuote }
      return Call(to: target, value: value, data: data + Hash.keccak256(data: Data("native-app".utf8)).prefix(4))
    }
    if quote.fallback == true {
      guard target.lowercased() == fallbackRouters[quote.chainId] else { throw SwapExecutionError.invalidQuote }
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
    return Call(to: swapRouter, value: value, data: EthereumAbi.encode(fn: fn) + Hash.keccak256(data: Data("native-app".utf8)).prefix(4))
  }

  static func input(_ call: Call, fee: TransferSigner.Fee, gasLimit: Int, nonce: Int, chainId: Int) throws -> EthereumSigningInput {
    try TransferSigner.contractCallInput(to: call.to, valueWei: call.value, data: call.data, fee: fee,
                                         gasLimit: gasLimit, nonce: nonce, chainId: chainId)
  }

  static func execute(_ quote: SwapQuote, owner: String, network: TransferNetwork = .mainnet, fee: TransferSigner.Fee? = nil, outputAsset: WalletAsset? = nil, networks: [BackendNetwork] = [], gasLimitOverride: UInt64? = nil) async throws -> Broadcast {
    guard network.chainID == quote.chainId,
          try await network.rpc.chainID() == network.chainID,
          owner.lowercased() == quote.from.lowercased(),
          try WalletService.shared.ethereumAddress().lowercased() == owner.lowercased() else {
      throw SwapExecutionError.unsupported
    }
    if quote.swapType == "cross-chain", !quote.targets(owner) { throw SwapExecutionError.invalidQuote }
    let swap = try prepare(quote)
    if quote.sellTokenAddress.lowercased() != native && quote.swapType != "unwrap" {
      guard let spender = quote.allowanceTarget, AddressValidation.looksLikeAddress(spender),
            quote.swapType == "cross-chain" || spender.lowercased() == swap.to.lowercased() else { throw SwapExecutionError.invalidQuote }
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
    let result = try await send(swap, owner: owner, network: network, fee: fee, quote: quote, networks: networks, gasLimitOverride: gasLimitOverride)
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

  private static func send(_ call: Call, owner: String, network: TransferNetwork, fee: TransferSigner.Fee?,
                           quote: SwapQuote? = nil, networks: [BackendNetwork] = [], gasLimitOverride: UInt64? = nil) async throws -> Broadcast {
    guard try await network.rpc.chainID() == network.chainID else { throw SwapExecutionError.unsupported }
    guard let value = Decimal(string: call.value, locale: Locale(identifier: "en_US_POSIX")) else { throw SwapExecutionError.invalidQuote }
    let gasLimit: Int
    if let gasLimitOverride {
      guard gasLimitOverride > 0, let override = Int(exactly: gasLimitOverride) else { throw SwapExecutionError.invalidQuote }
      gasLimit = override
    } else if let quote {
      gasLimit = try await estimateGasLimit(quote, call: call, owner: owner, network: network, networks: networks)
    } else {
      let gas = try await network.rpc.estimateGas(from: owner, to: call.to, value: value, data: call.data)
      gasLimit = NSDecimalNumber(decimal: gas).intValue * 12 / 10
    }
    let selectedFee: TransferSigner.Fee
    if let fee {
      selectedFee = fee
    } else {
      selectedFee = .legacy(AmountFormatting.plainString(try await network.rpc.gasPrice()))
    }
    let nonce = try await network.rpc.nonce(address: owner)
    let signed = try input(call, fee: selectedFee, gasLimit: gasLimit, nonce: nonce, chainId: network.chainID)
    let hash = try await network.rpc.sendRawTransaction(signedHex: WalletService.shared.sign(signed))
    return Broadcast(hash: hash, nonce: nonce, gasLimit: gasLimit, fee: selectedFee, call: call)
  }
  static func estimateGasLimit(_ quote: SwapQuote, call: Call, owner: String, network: TransferNetwork,
                               networks: [BackendNetwork]) async throws -> Int {
    let wrap = quote.swapType == "wrap" || quote.swapType == "unwrap"
    let chainUnits = networks.first { $0.id == quote.chainId }?.gasUnits?.basic?.swap
      ?? networks.first { $0.id == 1 }?.gasUnits?.basic?.swap
    let basic = chainUnits.flatMap(Int.init).flatMap { $0 > 0 && $0 <= Int.max / 3 ? $0 : nil } ?? 200_000
    let fallback = Int(quote.defaultGasLimit ?? "").flatMap { $0 > 0 ? $0 : nil }
      ?? (wrap ? (quote.swapType == "wrap" ? 30_000 : 40_000) : basic * 3 / 2)
    guard let value = Decimal(string: call.value, locale: Locale(identifier: "en_US_POSIX")) else {
      throw SwapExecutionError.invalidQuote
    }
    do {
      let gas = try await network.rpc.estimateGas(from: owner, to: call.to, value: value, data: call.data)
      var padded = gas * (wrap ? Decimal(string: "1.002")! : Decimal(string: "1.1")!)
      var rounded = Decimal()
      NSDecimalRound(&rounded, &padded, 0, .up)
      guard rounded > 0, rounded <= Decimal(Int.max) else { return fallback }
      return NSDecimalNumber(decimal: rounded).intValue
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      return fallback
    }
  }

  static func estimateClaimSwapGasLimit(_ quote: SwapQuote, call: Call, owner: String,
                                        network: TransferNetwork, networks: [BackendNetwork],
                                        approval: Call?) async throws -> Int {
    guard let approval, quote.swapType != "wrap", quote.swapType != "unwrap" else {
      return try await estimateGasLimit(quote, call: call, owner: owner, network: network, networks: networks)
    }
    if GasSimulation.supportsApprovalOverride(chainID: network.chainID), let target = quote.allowanceTarget {
      do {
        let slot = try await GasSimulation.traceApprovalSlot(rpc: network.rpc, from: owner, token: approval.to, data: approval.data)
        let amount = "0x" + Data.bigEndianDecimal(quote.sellAmount).hexString
        var start = 0
        var end = 16
        var guess = (end - start) / 2
        var highestFailed: Int?
        var lowestSuccess: Int?
        var lowestFailure: Int?
        while end > start {
          let gas = (guess + 4) * 50_000
          let transaction = ["from": owner, "to": target, "data": "0x" + call.data.hexString,
                             "value": "0x0", "gas": "0x" + String(gas, radix: 16),
                             "gasPrice": "0x" + String(100_000_000_000 as UInt64, radix: 16)]
          let succeeded: Bool
          do {
            try await GasSimulation.callWithStateOverride(rpc: network.rpc, transaction: transaction, token: approval.to, slot: slot, value: amount)
            succeeded = true
          } catch is CancellationError {
            throw CancellationError()
          } catch {
            succeeded = false
          }
          if succeeded {
            lowestSuccess = min(lowestSuccess ?? guess, guess)
            end = guess
            guess = max((end + start) / 2 - 1, highestFailed ?? 0)
          } else {
            highestFailed = max(highestFailed ?? guess, guess)
            lowestFailure = min(lowestFailure ?? guess, guess)
            start = guess
            guess = (end + start + 1) / 2
          }
          if let success = lowestSuccess,
             highestFailed.map({ $0 + 1 == success }) == true || success == 0 ||
              lowestFailure.map({ $0 == success - 1 }) == true {
            let estimate = (success + 4) * 50_000
            if estimate > 200_000 { return estimate }
            break
          }
          if highestFailed == 16 { break }
        }
      } catch is CancellationError {
        throw CancellationError()
      } catch {}
    }
    let units = networks.first { $0.id == quote.chainId }?.gasUnits?.basic?.swap
      ?? networks.first { $0.id == 1 }?.gasUnits?.basic?.swap
    let basic = units.flatMap(Int.init).flatMap { $0 > 0 && $0 <= Int.max / 3 ? $0 : nil } ?? 200_000
    return Int(quote.defaultGasLimit ?? "").flatMap { $0 > 0 ? $0 : nil } ?? basic * 3 / 2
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
    case .unsupported: return "This swap network is not supported."
    case .invalidQuote: return "The swap quote is invalid."
    case .reverted: return "The transaction reverted."
    case .receiptTimeout: return "The transaction has not been confirmed."
    }
  }
}
