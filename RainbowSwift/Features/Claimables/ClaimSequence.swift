// Port of src/raps/claimClaimable.ts
import Foundation
import WalletCore

enum ClaimSequence {
  // Port of src/raps/claimClaimable.ts: claim, unlock, then swap.
  struct SequentialState: Codable {
    let calls: [SwapSigner.Call]
    var completed = 0
    var pendingHash: String?
    var pendingSigned: String?
    var pendingBroadcastAttempted: Bool?
    var pendingAccepted: Bool?
    var hashes: [String] = []
  }

  static func prepareSequential(claims: [SwapSigner.Call], quote: SwapQuote, owner: String,
                                network: TransferNetwork) async throws -> SequentialState {
    guard !claims.isEmpty, network.chainID == quote.chainId,
          owner.lowercased() == quote.from.lowercased(),
          quote.swapType != "cross-chain" || quote.targets(owner) else { throw SwapExecutionError.invalidQuote }
    let swap = try SwapSigner.prepare(quote)
    var calls = claims
    if quote.sellTokenAddress.lowercased() != SwapSigner.native && quote.swapType != "unwrap" {
      let approval = try SwapApproval(quote: quote, swap: swap)
      let result = try await network.rpc.ethCall(to: quote.sellTokenAddress, data: approval.allowanceData(owner: owner))
      guard let current = Data(hexString: result.hasPrefix("0x") ? String(result.dropFirst(2)) : result) else {
        throw SwapExecutionError.invalidQuote
      }
      if approval.needsApproval(current) {
        calls.append(SwapSigner.Call(to: quote.sellTokenAddress, value: "0", data: approval.data(unlimited: false)))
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
        let signingInput = try SwapSigner.input(call, fee: fee, gasLimit: gasLimit, nonce: nonce, chainId: network.chainID)
        let signed = try await WalletService.shared.sign(signingInput)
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
        try await SwapSigner.waitForReceipt(hash, rpc: network.rpc)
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
  enum GasFallbackReason {
    case unsupportedTracing
    case noEstimate
    case tracingFailure(String)
  }

  enum GasEstimate {
    case swap(SwapSigner.GasEstimate)
    case simulated(Int)
    case fallback(Int, reason: GasFallbackReason)

    var gas: Int {
      switch self {
      case .swap(let estimate): return estimate.gas
      case .simulated(let gas), .fallback(let gas, _): return gas
      }
    }
  }

  static func estimateClaimSwapGasLimit(_ quote: SwapQuote, call: SwapSigner.Call, owner: String,
                                        network: TransferNetwork, networks: [BackendNetwork],
                                        approval: SwapSigner.Call?) async throws -> GasEstimate {
    guard let approval, quote.swapType != "wrap", quote.swapType != "unwrap" else {
      return .swap(try await SwapSigner.estimateGasLimit(quote, call: call, owner: owner, network: network, networks: networks))
    }
    var fallbackReason: GasFallbackReason = .unsupportedTracing
    if GasSimulation.supportsApprovalOverride(chainID: network.chainID), let target = quote.allowanceTarget {
      do {
        fallbackReason = .noEstimate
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
            if estimate > 200_000 { return .simulated(estimate) }
            break
          }
          if highestFailed == 16 { break }
        }
      } catch is CancellationError {
        throw CancellationError()
      } catch RPCError.node(let message) {
        let reason = message.lowercased()
        fallbackReason = reason.contains("method not found") || reason.contains("not supported") || reason.contains("not available")
          ? .unsupportedTracing : .tracingFailure(message)
      } catch {
        fallbackReason = .tracingFailure(error.localizedDescription)
      }
    }
    let units = networks.first { $0.id == quote.chainId }?.gasUnits?.basic?.swap
      ?? networks.first { $0.id == 1 }?.gasUnits?.basic?.swap
    let basic = units.flatMap(Int.init).flatMap { $0 > 0 && $0 <= Int.max / 3 ? $0 : nil } ?? 200_000
    return .fallback(Int(quote.defaultGasLimit ?? "").flatMap { $0 > 0 ? $0 : nil } ?? basic * 3 / 2,
                     reason: fallbackReason)
  }
}
