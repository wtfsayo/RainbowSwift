// Port of src/raps/claimClaimable.ts
import Foundation
import WalletCore

enum ClaimSequence {
  struct SwapRecovery: Codable {
    let outputSymbol: String
    let outputChain: Int
    let sequence: SequentialState
  }

  struct DirectRecovery: Codable {
    var completed: Int
    var hash: String?
    var signed: String?
    var nonce: Int?
    var broadcastAttempted: Bool?
    var accepted: Bool?
  }

  struct Recovery {
    let address: String
    let chainID: Int
    let claimID: String

    private var swapKey: String { "claimSwap.\(address.lowercased()).\(chainID).\(claimID)" }
    private var directKey: String { "claimTransaction.\(address.lowercased()).\(chainID).\(claimID)" }

    func restoreDirect() -> DirectRecovery? {
      guard let data = UserDefaults.standard.data(forKey: directKey) else { return nil }
      return try? JSONDecoder().decode(DirectRecovery.self, from: data)
    }

    func restoreSwap() -> SwapRecovery? {
      guard let data = UserDefaults.standard.data(forKey: swapKey) else { return nil }
      return try? JSONDecoder().decode(SwapRecovery.self, from: data)
    }

    func saveDirect(_ recovery: DirectRecovery) {
      if recovery.completed == 0 && recovery.hash == nil {
        clearDirect()
      } else {
        do { UserDefaults.standard.set(try JSONEncoder().encode(recovery), forKey: directKey) }
        catch { Log.error("[claim] Failed to encode transaction recovery: \(error.localizedDescription)") }
      }
    }

    func saveSwap(_ recovery: SwapRecovery) {
      if recovery.sequence.completed == 0 && recovery.sequence.pendingHash == nil {
        clearSwap()
      } else {
        do { UserDefaults.standard.set(try JSONEncoder().encode(recovery), forKey: swapKey) }
        catch { Log.error("[claim] Failed to encode swap recovery: \(error.localizedDescription)") }
      }
    }

    func clearDirect() { UserDefaults.standard.removeObject(forKey: directKey) }
    func clearSwap() { UserDefaults.standard.removeObject(forKey: swapKey) }
  }

  static func restoreDirect(_ recovery: Recovery, actionCount: Int) -> DirectRecovery? {
    guard let state = recovery.restoreDirect(), state.completed <= actionCount else { return nil }
    if state.completed == actionCount { recovery.clearDirect() }
    return state
  }

  static func validate(actions: [AddysClaimable.Action], chainID: Int,
                       network: TransferNetwork) async throws {
    guard try await network.rpc.chainID() == network.chainID,
          actions.allSatisfy({ action in
            guard (action.chainID ?? chainID) == network.chainID,
                  let to = action.addressTo, AddressValidation.isValidAddress(to),
                  let calldata = action.calldata, Data(hexString: calldata) != nil else { return false }
            return true
          }) else { throw RPCError.badResponse }
  }

  @MainActor
  static func executeClaimSwap(_ state: inout SequentialState, claimCount: Int, owner: String,
                               network: TransferNetwork, recovery: Recovery, outputSymbol: String,
                               outputChain: Int, onProgress: (SequentialState) -> Void,
                               onSwapFailed: () -> Void) async throws {
    do {
      try await executeSequential(&state, owner: owner, network: network, recovery: recovery,
        outputSymbol: outputSymbol, outputChain: outputChain, onProgress: onProgress)
      onProgress(state)
      recovery.clearSwap()
    } catch {
      let definitive: Bool
      if let executionError = error as? SwapExecutionError, case .reverted = executionError {
        definitive = true
      } else {
        definitive = false
      }
      onProgress(state)
      if definitive && state.completed >= claimCount {
        onSwapFailed()
        recovery.clearSwap()
      } else {
        recovery.saveSwap(SwapRecovery(outputSymbol: outputSymbol, outputChain: outputChain, sequence: state))
      }
      throw error
    }
  }

  @MainActor
  static func executeSponsored(_ action: AddysClaimable.Action, owner: String, isLedger: Bool,
                               canClaim: () -> Bool) async throws -> Bool {
    guard canClaim(), try WalletService.shared.ethereumAddress().lowercased() == owner.lowercased(),
          let base = URL(string: Env.addysBaseURL), let rawURL = action.url,
          let url = URL(string: rawURL), url.scheme == "https",
          url.host?.lowercased() == base.host?.lowercased(), url.port == base.port,
          let method = action.method, method == "GET" || method == "POST",
          !Env.addysAPIKey.isEmpty else { throw URLError(.badURL) }
    if !isLedger {
      _ = try await WalletService.shared.signingKey()
    }
    guard canClaim(), try WalletService.shared.ethereumAddress().lowercased() == owner.lowercased() else {
      throw WalletError.invalidAddress
    }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("Bearer \(Env.addysAPIKey)", forHTTPHeaderField: "Authorization")
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      throw URLError(.badServerResponse)
    }
    let payload = try JSONDecoder().decode(SponsoredClaimResponse.self, from: data).payload
    guard payload.success else { throw URLError(.badServerResponse) }
    return payload.claimTransactionStatus?.transactionHash == nil
  }

  @MainActor
  static func executeDirect(_ state: inout DirectRecovery, actions: [AddysClaimable.Action],
                            owner: String, network: TransferNetwork, recovery: Recovery,
                            canClaim: () -> Bool, onProgress: (DirectRecovery) -> Void) async throws {
    func checkpoint() {
      recovery.saveDirect(state)
      onProgress(state)
    }
    func clearPending() {
      state.hash = nil
      state.signed = nil
      state.nonce = nil
      state.broadcastAttempted = nil
      state.accepted = nil
    }
    for action in actions.dropFirst(state.completed) {
      guard (action.chainID ?? network.chainID) == network.chainID,
            let to = action.addressTo, let calldata = action.calldata,
            let data = Data(hexString: calldata) else { throw RPCError.badResponse }
      if state.hash == nil {
        let gas = try await network.rpc.estimateGas(from: owner, to: to, value: 0, data: data)
        let settings = try await GasSuggestions.fetch(network: network)
        let gasPrice = settings.maxFee(for: .fast)
        let balance = try await network.rpc.balance(address: owner)
        guard gas > 0, gas <= Decimal(Int.max), balance >= gas * gasPrice else { throw RPCError.badResponse }
        let nonce = try await network.rpc.nonce(address: owner)
        guard canClaim(), try WalletService.shared.ethereumAddress().lowercased() == owner.lowercased() else {
          throw WalletError.invalidAddress
        }
        let fee: TransferSigner.Fee = settings.isEIP1559
          ? .eip1559(maxFee: AmountFormatting.plainString(gasPrice), priorityFee: AmountFormatting.plainString(settings.priority(for: .fast)))
          : .legacy(AmountFormatting.plainString(gasPrice))
        let input = try TransferSigner.contractCallInput(to: to, valueWei: "0", data: data,
          fee: fee, gasLimit: NSDecimalNumber(decimal: gas).intValue,
          nonce: nonce, chainId: network.chainID)
        let signed = try await WalletService.shared.sign(input)
        guard try await network.rpc.chainID() == network.chainID,
              let bytes = Data(hexString: signed.hasPrefix("0x") ? String(signed.dropFirst(2)) : signed) else {
          throw RPCError.badResponse
        }
        state.hash = "0x" + Hash.keccak256(data: bytes).hexString
        state.signed = signed
        state.nonce = nonce
        state.broadcastAttempted = false
        state.accepted = false
        checkpoint()
      }
      guard let hash = state.hash, let signed = state.signed, state.nonce != nil else { throw RPCError.badResponse }
      if try await network.rpc.transactionReceipt(hash: hash) == nil {
        let firstAttempt = state.broadcastAttempted == false && state.accepted == false
        state.broadcastAttempted = true
        checkpoint()
        do {
          let returned = try await network.rpc.sendRawTransaction(signedHex: signed)
          guard returned.lowercased() == hash.lowercased() else { throw RPCError.badResponse }
          state.accepted = true
          checkpoint()
        } catch RPCError.node(let message) {
          let reason = message.lowercased()
          if reason.contains("already known") || reason.contains("known transaction") {
            state.accepted = true
            checkpoint()
          } else {
            if firstAttempt && isDefinitiveBroadcastRejection(reason) {
              clearPending()
              checkpoint()
            }
            throw RPCError.node(message)
          }
        }
      }
      do {
        try await SwapSigner.waitForReceipt(hash, rpc: network.rpc)
      } catch SwapExecutionError.reverted {
        clearPending()
        checkpoint()
        throw SwapExecutionError.reverted
      }
      state.completed += 1
      clearPending()
      checkpoint()
    }
    recovery.clearDirect()
  }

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
                                recovery: Recovery, outputSymbol: String, outputChain: Int,
                                onProgress: (SequentialState) -> Void) async throws {
    func checkpoint(_ state: SequentialState) {
      recovery.saveSwap(SwapRecovery(outputSymbol: outputSymbol, outputChain: outputChain, sequence: state))
      onProgress(state)
    }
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
        checkpoint(state)
      }
      if let hash = state.pendingHash, let signed = state.pendingSigned,
         try await network.rpc.transactionReceipt(hash: hash) == nil {
        guard let bytes = Data(hexString: signed.hasPrefix("0x") ? String(signed.dropFirst(2)) : signed),
              ("0x" + Hash.keccak256(data: bytes).hexString).lowercased() == hash.lowercased() else {
          throw SwapExecutionError.invalidQuote
        }
        let firstAttempt = state.pendingBroadcastAttempted == false && state.pendingAccepted == false
        state.pendingBroadcastAttempted = true
        checkpoint(state)
        do {
          let returned = try await network.rpc.sendRawTransaction(signedHex: signed)
          guard returned.lowercased() == hash.lowercased() else { throw RPCError.badResponse }
          state.pendingAccepted = true
          checkpoint(state)
        } catch RPCError.node(let message) {
          let reason = message.lowercased()
          if reason.contains("already known") || reason.contains("known transaction") {
            state.pendingAccepted = true
            checkpoint(state)
          } else {
            if firstAttempt && isDefinitiveBroadcastRejection(reason) {
              state.pendingHash = nil
              state.pendingSigned = nil
              state.pendingBroadcastAttempted = nil
              state.pendingAccepted = nil
              checkpoint(state)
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
      checkpoint(state)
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
private struct SponsoredClaimResponse: Decodable {
  struct Payload: Decodable {
    struct TransactionStatus: Decodable {
      let transactionHash: String?
      enum CodingKeys: String, CodingKey { case transactionHash = "transaction_hash" }
    }
    let success: Bool
    let claimTransactionStatus: TransactionStatus?
    enum CodingKeys: String, CodingKey { case success; case claimTransactionStatus = "claim_transaction_status" }
  }
  let payload: Payload
}
