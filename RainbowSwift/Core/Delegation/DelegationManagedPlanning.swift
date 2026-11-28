// SDK managedExecution.ts, prepareRouteExecution.ts, directPrepareExpectations.ts and client/service.ts.
import Foundation

struct ManagedRouteReview {
  let route: RelayAssetRoute
  fileprivate let execution: SponsoredCallsReview
  var executionId: String { execution.executionId }
  var terms: RelayQuoteTerms { execution.terms }
  var sourceCalls: [RelayCall] { execution.sourceCalls }
  var walletRequests: [[String: Any]] { execution.walletRequests }
}

extension DelegationExecutionService {
  func prepareSponsoredCalls(account: Account, network: BackendNetwork, calls: [RelayCall]) async throws -> SponsoredCallsReview? {
    guard network.sponsorshipEligible else { return nil }
    return try await prepareManagedCalls(account: account, chainId: network.id, calls: calls, feeAsset: nil)
  }

  /// Required ERC-20 fees never fall back to a wallet-paid native transaction. Preferred fees may.
  func prepareCalls(account: Account, chainId: Int, calls: [RelayCall], feeAsset: RelayChainAsset, preferred: Bool = false) async throws -> DelegationCallsReview? {
    do {
      if let review = try await prepareManagedCalls(account: account, chainId: chainId, calls: calls, feeAsset: feeAsset) { return .managed(review) }
    } catch {
      try Task.checkCancellation()
      if !preferred { throw error }
    }
    guard preferred else { return nil }
    return try await prepareCalls(account: account, chainId: chainId, calls: calls, sponsor: false)
  }

  private func prepareManagedCalls(account: Account, chainId: Int, calls: [RelayCall], feeAsset: RelayChainAsset?) async throws -> SponsoredCallsReview? {
    guard canUseDelegatedExecution(account: account), let network = TransferNetwork.broadcasting(chainId: chainId) else { return nil }
    let rpc = DelegationRPC(network: network), address = account.address
    let status = try await DelegationStatusClient().network(address: address, chainId: chainId)
    let onchain = try await rpc.delegatedContract(account: address)
    guard let authority = Self.authority(status: status, chainId: chainId, onchain: onchain) else { return nil }
    try await rpc.verifyRuntime(contract: authority.address)
    let client = try RainbowRelayClient.configured(remoteConfig: remoteConfig)
    let batch = try RelayCallHash.batch(calls)
    let intent: [String: Any] = ["kind": "call-batch", "calls": batch.calls.map(\.wire), "value": batch.value]
    let id = try RainbowRelayClient.requestID()
    func program(_ source: [RelayCall]) async throws -> [DelegatedWalletProgram.Request] {
      let sequence = try await rpc.signedExecuteSequence(account: address)
      let nonce = authority.code == 2 ? try await rpc.latestNonce(account: address) : nil
      return try DelegatedWalletProgram.build(chainId: chainId, account: address, implementation: authority.address,
        calls: source, sequence: String(sequence), authorizationNonce: nonce)
    }
    func fixed(_ source: [RelayCall], _ steps: [DelegatedWalletProgram.Request]) -> [String: Any] {
      ["sourceExecution": ["calls": source.map(\.wire), "value": batch.value], "walletProgram": steps.map(\.wire)]
    }
    var base: [String: Any] = ["chainId": chainId, "account": address, "intent": intent]
    var source = batch.calls
    var plannedMax: String?, plannedDerivation: String?
    if let feeAsset {
      guard feeAsset.chainId == chainId else { throw Failure.unavailable }
      let probe = [try RelayExactCallFees.transfer(asset: feeAsset, amount: "1")] + source
      var request = base
      request["fixedExecution"] = try await fixed(probe, program(probe))
      request["requestedFees"] = ["payer": "user", "asset": feeAsset.wire] as [String: Any]
      let response = try await client.request(.planFees, body: request)
      guard let fees = response["preparedFees"] as? [String: Any], fees["payer"] as? String == "user",
            let asset = fees["asset"] as? [String: Any], try RelayPreparedDecoder.integer(asset["chainId"]) == chainId,
            asset["kind"] as? String == "erc20", let token = asset["address"] as? String,
            feeAsset.asset.address?.caseInsensitiveCompare(token) == .orderedSame, let maximum = fees["maxFee"] as? String else { throw RelayPreparedDecoder.Failure.malformed }
      let derivation = try RelayPreparedDecoder.feeDerivation(fees["feeDerivation"])
      let digest = try derivation.hash()
      try derivation.validate(expectedHash: digest, expectedMaxFee: maximum)
      plannedMax = try RelayFeeDerivation.Natural(maximum).decimal
      plannedDerivation = digest
      source.insert(try RelayExactCallFees.transfer(asset: feeAsset, amount: maximum), at: 0)
      base["preparedFees"] = fees
    }
    let steps = try await program(source)
    base["fixedExecution"] = fixed(source, steps)
    base["providerFundingMode"] = "sponsored"
    base["clientRequestId"] = id
    base["delegationDecision"] = Self.decisionWire(authority, chainId: chainId)
    base["chainSetHash"] = try RelayChainSetHash.hash([chainId])
    let zero = "0x" + String(repeating: "0", count: 64)
    var expected = RelayExpectedExecution(chainId: chainId, account: address, calls: source, value: batch.value, walletProgram: steps,
      walletCursor: 0, authorityCode: authority.code, authorityAddress: authority.address, expectedPayer: feeAsset == nil ? "sponsor" : "user",
      quoteSigner: client.quoteSigner, chainIds: [chainId], clientRequestId: id, policyBindingHash: zero, runtimeBindingHash: zero,
      maxAdjustmentBps: 100, maxAbsoluteFee: nil)
    expected.requestedIntentHash = try RelayCallHash.prepareIntent(batch.calls, value: batch.value)
    let prepared = try await client.prepare(body: base, expected: expected, now: Int64(Date().timeIntervalSince1970))
    if let feeAsset {
      guard feeAsset.matches(prepared.terms), try RelayFeeDerivation.Natural(prepared.terms.maxFee).decimal == plannedMax,
            prepared.terms.feeDerivationHash == plannedDerivation else { throw RelayFeeDerivation.Failure.feeMismatch }
    }
    expected.walletCursor = prepared.walletCursor
    return SponsoredCallsReview(client: client, prepared: prepared, expected: expected)
  }

  func prepareRoute(account: Account, chainId: Int, route: RelayAssetRoute, fees: RelayRouteFees? = nil,
                    preferred: Bool = false) async throws -> ManagedRouteReview? {
    guard canUseDelegatedExecution(account: account), let network = TransferNetwork.broadcasting(chainId: chainId) else { return nil }
    let client = try RainbowRelayClient.configured(remoteConfig: remoteConfig)
    let intentHash = try RelayCallHash.prepareIntent(route)
    let chains = [chainId, route.destination.chainId], id = try RainbowRelayClient.requestID()
    var body: [String: Any] = ["chainId": chainId, "account": account.address, "intent": try route.wire(), "clientRequestId": id,
      "chainSetHash": try RelayChainSetHash.hash(chains)]
    if let fees { body["providerFundingMode"] = fees.payer == "sponsor" ? "sponsored" : "unsponsored" }
    // The SDK omits the advisory decision on read errors; an unavailable decision is an explicit JSON null.
    do {
      let status = try await DelegationStatusClient().network(address: account.address, chainId: chainId)
      let onchain = try await DelegationRPC(network: network).delegatedContract(account: account.address)
      if DelegationStatusKind.isRainbowDelegated(status?.delegationStatus), let onchain {
        body["delegationDecision"] = Self.decisionWire((1, onchain), chainId: chainId)
      } else if let decision = Self.authority(status: status, chainId: chainId, onchain: onchain) {
        body["delegationDecision"] = Self.decisionWire(decision, chainId: chainId)
      } else { body["delegationDecision"] = NSNull() }
    } catch { try Task.checkCancellation() }
    let prepared = try await RelayPreparedDecoder.decode(client.request(.prepare, body: body))
    let steps = try prepared.walletProgram.map(DelegatedWalletProgram.Request.init(wire:))
    let authority = try DelegatedWalletProgram.routeAuthority(steps)
    let zero = "0x" + String(repeating: "0", count: 64)
    var expected = RelayExpectedExecution(chainId: chainId, account: account.address, calls: prepared.calls, value: prepared.value,
      walletProgram: steps, walletCursor: prepared.walletCursor, authorityCode: authority.code, authorityAddress: authority.address,
      expectedPayer: preferred ? prepared.terms.payer : fees?.payer ?? prepared.terms.payer, quoteSigner: client.quoteSigner,
      chainIds: chains, clientRequestId: id, policyBindingHash: zero, runtimeBindingHash: zero, maxAdjustmentBps: 100, maxAbsoluteFee: nil)
    expected.requestedIntentHash = intentHash
    try RelayPreflight.validate(prepared, expected: expected, now: Int64(Date().timeIntervalSince1970))
    if !preferred, case .user(let asset)? = fees, let asset, !asset.matches(prepared.terms) { throw RelayFeeDerivation.Failure.feeMismatch }
    return ManagedRouteReview(route: route, execution: .init(client: client, prepared: prepared, expected: expected))
  }

  @MainActor func execute(_ review: ManagedRouteReview, wallet: WalletService) async throws -> ManagedExecutionStatus {
    try await execute(review.execution, wallet: wallet)
  }

  private static func decisionWire(_ authority: (code: UInt8, address: String), chainId: Int) -> [String: Any] {
    authority.code == 2 ? ["type": "AUTHORIZE", "delegation": ["chainId": chainId, "contractAddress": authority.address]] :
      ["type": "ALREADY_DELEGATED", "contractAddress": authority.address]
  }
}
