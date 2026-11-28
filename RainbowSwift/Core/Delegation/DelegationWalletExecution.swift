// SDK callsPlanner.ts, executeRevokeDelegation.ts, transactionGas.ts and RevokeDelegationPanel.tsx.
import Foundation
import WalletCore

enum DelegationCallsReview {
  case managed(SponsoredCallsReview)
  case wallet(DelegationWalletReview)
}
enum DelegationCallsResult {
  case managed(ManagedExecutionStatus)
  case wallet(DelegationWalletReceipt)
}

enum DelegationGasEstimate {
  case estimated(Int)
  case fallback(Int, Error)

  var gas: Int {
    switch self {
    case .estimated(let gas), .fallback(let gas, _): return gas
    }
  }
}

struct DelegationWalletReview {
  fileprivate let account: String
  fileprivate let chainId: Int
  fileprivate let authorizationTarget: String?
  let to: String
  let data: Data
  let value: String
  let gasEstimate: DelegationGasEstimate
  var requiresDelegationAuthorization: Bool { authorizationTarget != nil }
}

struct DelegationWalletReceipt {
  let hash: String
  let to: String
  let data: Data
  let value: String
  let nonce: Int
  let gasLimit: Int
  let maxFeePerGas: String
  let maxPriorityFeePerGas: String
  let gasPricingType: String
  let requiresDelegationAuthorization: Bool
}

extension DelegationExecutionService {
  func prepareCalls(account: Account, chainId: Int, calls: [RelayCall], sponsor: Bool) async throws -> DelegationCallsReview? {
    if sponsor { return try await prepareSponsoredCalls(account: account, chainId: chainId, calls: calls).map(DelegationCallsReview.managed) }
    guard canUseDelegatedExecution(account: account), let network = TransferNetwork.broadcasting(chainId: chainId) else { return nil }
    let batch = try RelayCallHash.batch(calls)
    let rpc = DelegationRPC(network: network)
    let address = account.address
    let status = try await DelegationStatusClient().network(address: address, chainId: chainId)
    let onchain = try await rpc.delegatedContract(account: address)
    let decision = Self.authority(status: status, chainId: chainId, onchain: onchain)
    let target: String?, to: String, data: Data
    if let decision {
      try await rpc.verifyRuntime(contract: decision.address)
      target = decision.code == 2 ? decision.address : nil
      to = address
      data = try RelayCallHash.executeCalldata(batch.calls)
    } else {
      guard calls.count == 1 else { return nil }
      target = nil
      to = batch.calls[0].to
      guard let bytes = Data(hexString: batch.calls[0].data) else { throw RelayCallHash.Failure.invalidCall }
      data = bytes
    }
    var tx: [String: Any] = ["from": address, "to": to, "value": try DelegationTransaction.quantity(batch.value), "data": "0x" + data.hexString]
    let gas: DelegationGasEstimate
    if let target {
      let nonce = try await rpc.pendingNonce(account: address)
      tx["authorizationList"] = [["address": target, "chainId": "0x" + String(chainId, radix: 16), "nonce": "0x" + String(nonce, radix: 16)]]
      do { gas = .estimated(try await rpc.estimate(tx)) }
      catch { try Task.checkCancellation(); gas = .fallback(100_000, error) }
    } else { gas = .estimated(try await rpc.estimate(tx)) }
    return .wallet(DelegationWalletReview(account: address, chainId: chainId, authorizationTarget: target, to: to,
      data: data, value: batch.value, gasEstimate: gas))
  }

  @MainActor
  func execute(_ review: DelegationCallsReview, wallet: WalletService, fee: TransferSigner.Fee? = nil) async throws -> DelegationCallsResult {
    switch review {
    case .managed(let prepared): return .managed(try await execute(prepared, wallet: wallet))
    case .wallet(let prepared):
      guard DelegationStatusClient.enabled(remoteConfig: remoteConfig), Self.isEnabled(address: prepared.account),
            DelegationSigner(wallet: wallet).canSign(account: prepared.account), let network = TransferNetwork.broadcasting(chainId: prepared.chainId) else { throw Failure.unavailable }
      let rpc = DelegationRPC(network: network)
      let maxFee: String
      let priorityFee: String
      if case let .eip1559(maximum, priority)? = fee {
        maxFee = maximum
        priorityFee = priority
      } else {
        let fees = try await rpc.estimateFees()
        maxFee = fees.maxFee
        priorityFee = fees.priorityFee
      }
      return .wallet(try await submit(account: prepared.account, to: prepared.to, data: prepared.data, value: prepared.value,
        target: prepared.authorizationTarget, rpc: rpc, maxFee: maxFee, priorityFee: priorityFee, wallet: wallet))
    }
  }

  @MainActor
  func revoke(account: Account, chainId: Int, maxFeePerGas: String, maxPriorityFeePerGas: String, wallet: WalletService) async throws -> String {
    // Revocation must still work after the user has disabled delegation.
    guard !account.isReadOnly, account.ledgerDeviceID == nil, DelegationSigner(wallet: wallet).canSign(account: account.address),
          chainId > 0, let network = TransferNetwork.broadcasting(chainId: chainId) else { throw Failure.unavailable }
    let receipt = try await submit(account: account.address, to: account.address, data: Data(), value: "0",
      target: DelegationTransaction.zeroAddress, rpc: DelegationRPC(network: network), maxFee: maxFeePerGas,
      priorityFee: maxPriorityFeePerGas, wallet: wallet)
    return receipt.hash
  }

  @MainActor
  private func submit(account: String, to: String, data: Data, value: String, target: String?, rpc: DelegationRPC,
                      maxFee: String, priorityFee: String, wallet: WalletService) async throws -> DelegationWalletReceipt {
    let chain = rpc.network.chainID
    let nonce = try await rpc.pendingNonce(account: account)
    let fees = try (DelegationTransaction.quantity(maxFee), DelegationTransaction.quantity(priorityFee))
    let amount = try DelegationTransaction.quantity(value)
    var tx: [String: Any] = ["from": account, "to": to, "data": "0x" + data.hexString, "value": amount]
    var auth: DelegationSigner.Authorization?
    if let target {
      let signed = try await DelegationSigner(wallet: wallet).signAuthorization(account: account, chainId: chain, contract: target, nonce: nonce + 1)
      func compact(_ hex: String) -> String {
        let digits = hex.dropFirst(2).drop(while: { $0 == "0" }); return digits.isEmpty ? "0x0" : "0x" + digits
      }
      tx["authorizationList"] = [["address": target, "chainId": "0x" + String(chain, radix: 16),
        "nonce": "0x" + String(signed.nonce, radix: 16), "yParity": "0x" + String(signed.yParity, radix: 16), "r": compact(signed.r), "s": compact(signed.s)]]
      auth = signed
    }
    let gas: Int
    do {
      let estimate = try await rpc.estimate(tx)
      guard estimate <= Int.max / 2 else { throw RPCError.badResponse }
      gas = max(estimate + estimate / 5, auth == nil ? 0 : estimate + 50_000)
    } catch RPCError.node(let message) where target == DelegationTransaction.zeroAddress && message.lowercased().contains("intrinsic gas too low") {
      gas = 96_000
    }
    tx["gas"] = "0x" + String(gas, radix: 16)
    tx["nonce"] = "0x" + String(nonce, radix: 16)
    tx["maxFeePerGas"] = fees.0
    tx["maxPriorityFeePerGas"] = fees.1
    _ = try await rpc.call("eth_call", [tx, "latest"])
    let signed: String
    if let auth {
      signed = try await DelegationSigner(wallet: wallet).signTransaction(.init(account: account, chainId: chain, nonce: nonce, gas: gas,
        priorityFee: priorityFee, maxFee: maxFee, value: value, data: data, authorization: auth))
    } else {
      let input = try TransferSigner.contractCallInput(to: to, valueWei: value, data: data,
        fee: .eip1559(maxFee: maxFee, priorityFee: priorityFee), gasLimit: gas, nonce: nonce, chainId: chain)
      signed = try await DelegationSigner(wallet: wallet).signCall(input, account: account)
    }
    let hash = try await rpc.call("eth_sendRawTransaction", ["0x" + signed])
    if let target { await DelegationStatusClient.record(address: account, chainId: chain, contract: target == DelegationTransaction.zeroAddress ? nil : target) }
    return DelegationWalletReceipt(hash: hash, to: to, data: data, value: value, nonce: nonce, gasLimit: gas,
      maxFeePerGas: maxFee, maxPriorityFeePerGas: priorityFee, gasPricingType: "eip1559", requiresDelegationAuthorization: auth != nil)
  }
}

extension DelegationRPC {
  @MainActor
  func broadcastRelayTransaction(_ call: RelayCall, account: String, wallet: WalletService) async throws -> String {
    guard let data = Data(hexString: call.data) else { throw RPCError.badResponse }
    let fee = try await estimateWalletFee()
    let nonce = try await pendingNonce(account: account)
    let gas = try await estimate(["from": account, "to": call.to, "data": call.data, "value": try DelegationTransaction.quantity(call.value)])
    let input = try TransferSigner.contractCallInput(to: call.to, valueWei: call.value, data: data,
      fee: fee, gasLimit: gas, nonce: nonce, chainId: network.chainID)
    let signed = try await DelegationSigner(wallet: wallet).signCall(input, account: account)
    return try await self.call("eth_sendRawTransaction", ["0x" + signed])
  }
}

private extension DelegationRPC {
  func estimate(_ tx: [String: Any]) async throws -> Int {
    let raw = try await call("eth_estimateGas", [tx])
    guard raw.hasPrefix("0x"), let gas = Int(raw.dropFirst(2), radix: 16), gas > 0 else { throw RPCError.badResponse }
    return gas
  }

  func pendingNonce(account: String) async throws -> Int {
    let raw = try await call("eth_getTransactionCount", [account, "pending"])
    guard raw.hasPrefix("0x"), let nonce = Int(raw.dropFirst(2), radix: 16), (0..<9_007_199_254_740_991).contains(nonce) else { throw RPCError.badResponse }
    return nonce
  }

  func estimateFees() async throws -> (maxFee: String, priorityFee: String) {
    switch try await estimateWalletFee() {
    case .eip1559(let maximum, let priority): return (maximum, priority)
    case .legacy(let price): return (price, "0")
    }
  }

  func estimateWalletFee() async throws -> TransferSigner.Fee {
    typealias Natural = RelayFeeDerivation.Natural
    func number(_ raw: String) throws -> Natural {
      guard raw.hasPrefix("0x") else { throw RPCError.badResponse }
      return try Natural(DelegatedWalletProgram.decimalValue(raw))
    }
    guard let block = try await rpcResult("eth_getBlockByNumber", ["latest", false]) as? [String: Any] else { throw RPCError.badResponse }
    guard let baseHex = block["baseFeePerGas"] as? String else {
      return try await .legacy(number(call("eth_gasPrice", [])).decimal)
    }
    let base = try number(baseHex)
    let priority: Natural
    do { priority = try await number(call("eth_maxPriorityFeePerGas", [])) }
    catch {
      try Task.checkCancellation()
      let price = try await number(call("eth_gasPrice", []))
      priority = price >= base ? price - base : .zero
    }
    let maximum = (base * 12).divided(by: 10).0 + priority
    return .eip1559(maxFee: maximum.decimal, priorityFee: priority.decimal)
  }
}
