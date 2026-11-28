// Port of src/systems/funding/execution/depositRapExecution.ts
// (executeDepositRap: direct transfer / swap / crosschainSwap),
// raps/unlockAndSwap.ts + unlockAndCrosschainSwap.ts + approval.ts (approve then fill), raps/actions/unlock.ts
// (unlimited approval, MaxUint256), raps/actions/crosschainSwap.ts executeCrosschainSwap (prepareFillCrosschainQuote:
// quote.to / quote.data + referrer code / quote.value), and the post-submit work of
// src/features/polymarket/utils/createPolymarketDepositSubmission.ts (wait for USDC.e, wrapUsdcToPusd, CLOB sync).
import Foundation
import WalletCore

enum PolymarketDepositExecutor {
  struct Submission {
    let hash: String?
    let confirmationChainID: Int
    let managedExecutionID: String?
    let relay: DelegationExecutionService?

    init(hash: String?, confirmationChainID: Int, managedExecutionID: String? = nil, relay: DelegationExecutionService? = nil) {
      self.hash = hash
      self.confirmationChainID = confirmationChainID
      self.managedExecutionID = managedExecutionID
      self.relay = relay
    }
  }

  private static let maxUint256 = Data(repeating: 0xff, count: 32)

  // MARK: Approvals

  /// resolveApprovalRequirement (raps/approval.ts:36-52): native sells and wrap/unwrap never need approval.
  static func allowanceTarget(for quote: SwapQuote) -> String? {
    guard quote.sellTokenAddress.lowercased() != SwapSigner.native, quote.swapType != "wrap", quote.swapType != "unwrap",
          let target = quote.allowanceTarget, AddressValidation.looksLikeAddress(target) else { return nil }
    return target
  }

  /// needsTokenApproval (raps/actions/unlock.ts:81-108): any read failure counts as "needs approval".
  static func needsApproval(quote: SwapQuote, owner: String, spender: String, rpc: EthereumRPC) async throws -> Bool {
    try await needsApproval(token: quote.sellTokenAddress, owner: owner, spender: spender, amount: quote.sellAmount, rpc: rpc)
  }

  static func needsApproval(token: String, owner: String, spender: String, amount: String, rpc: EthereumRPC) async throws -> Bool {
    guard let required = Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")),
          let ownerWord = word(owner), let spenderWord = word(spender) else { return true }
    guard let result = try? await rpc.ethCall(to: token, data: "0xdd62ed3e" + ownerWord + spenderWord),
          let allowance = Decimal(hexQuantity: result) else { return true }
    return allowance < required
  }

  /// `approve(spender, MaxUint256)` calldata.
  static func approveData(spender: String) -> Data? {
    guard AddressValidation.looksLikeAddress(spender), let address = Data(hexString: String(spender.dropFirst(2))) else { return nil }
    return Data([0x09, 0x5e, 0xa7, 0xb3]) + Data(repeating: 0, count: 12) + address + maxUint256
  }

  private static func word(_ address: String) -> String? {
    AddressValidation.looksLikeAddress(address) ? String(repeating: "0", count: 24) + address.dropFirst(2).lowercased() : nil
  }

  // prepareSponsoredDepositExecution.ts:62-103; atomicSwapPreparation.ts:46-80.
  static func sponsoredCalls(plan: PolymarketDepositPlan, owner: String, recipient: String,
                             asset: WalletAsset) async throws -> [RelayCall] {
    guard let network = TransferNetwork.broadcasting(chainId: asset.chainId) else { throw PolymarketDepositError.unsupportedNetwork }
    switch plan {
    case .transfer(let amount):
      let data = try TransferSigner.erc20TransferData(to: recipient, amountUnits: amount)
      return [RelayCall(to: asset.address, value: "0x0", data: "0x" + data.hexString)]
    case .swap(let quote), .bridge(let quote, _):
      return try await SwapAtomicCalls.prepare(quote, owner: owner, network: network)
    }
  }

  // MARK: Execution

  /// executeDepositRap: submits the deposit with the selected fee and returns the source-chain transaction hash.
  /// Every transaction is signed with the one authenticated Polymarket signer (RN loads the wallet once, `submission.prepare`).
  static func execute(plan: PolymarketDepositPlan, owner: String, recipient: String, asset: WalletAsset,
                      fee: TransferSigner.Fee, signer: PolymarketSigner) async throws -> Submission {
    guard let network = TransferNetwork.broadcasting(chainId: asset.chainId),
          try await network.rpc.chainID() == network.chainID else { throw PolymarketDepositError.unsupportedNetwork }
    guard signer.address.lowercased() == owner.lowercased() else { throw PolymarketDepositError.noWallet }
    let defaultGasLimit = PolymarketDepositGasLimit.defaultLimit(chainID: asset.chainId) * 3 / 2
    switch plan {
    case .transfer(let amount):
      // executeDirectTransfer: ERC-20 transfer(recipient, amount), gas limit estimated with 1.2 padding.
      let data = try TransferSigner.erc20TransferData(to: recipient, amountUnits: amount)
      let hash = try await send(to: asset.address, value: "0", data: data, owner: owner, network: network, fee: fee,
                                padding: Decimal(string: "1.2")!, signer: signer)
      return Submission(hash: hash, confirmationChainID: asset.chainId)

    case .swap(let quote):
      // unlockAndSwap + swap action: approve (when needed) then fillQuote through the Rainbow router.
      let call = try SwapSigner.prepare(quote)
      if quote.sellTokenAddress.lowercased() != SwapSigner.native {
        guard let spender = allowanceTarget(for: quote), spender.lowercased() == call.to.lowercased() else {
          throw PolymarketDepositError.invalidQuote
        }
        try await approveIfNeeded(quote: quote, owner: owner, spender: spender, network: network, fee: fee, signer: signer)
      }
      let hash = try await send(to: call.to, value: call.value, data: call.data, owner: owner, network: network, fee: fee,
                                padding: Decimal(string: "1.1")!, signer: signer,
                                fallbackGasLimit: quote.defaultGasLimit.flatMap(Int.init) ?? defaultGasLimit)
      return Submission(hash: hash, confirmationChainID: asset.chainId)

    case .bridge(let quote, let routes):
      // unlockAndCrosschainSwap + crosschainSwap action.
      if quote.sellTokenAddress.lowercased() != SwapSigner.native {
        guard let spender = allowanceTarget(for: quote) else { throw PolymarketDepositError.invalidQuote }
        try await approveIfNeeded(quote: quote, owner: owner, spender: spender, network: network, fee: fee, signer: signer)
      }
      guard let target = quote.to, let hex = quote.data, let value = quote.value,
            let calldata = Data(hexString: hex.hasPrefix("0x") ? String(hex.dropFirst(2)) : hex) else {
        throw PolymarketDepositError.invalidQuote
      }
      let hash = try await send(to: target, value: value, data: calldata + referrerCode(), owner: owner, network: network, fee: fee,
                                padding: Decimal(string: "1.1")!, signer: signer,
                                fallbackGasLimit: routes.firstRouteGasLimit ?? quote.defaultGasLimit.flatMap(Int.init) ?? defaultGasLimit)
      return Submission(hash: hash, confirmationChainID: asset.chainId)
    }
  }

  /// unlock action: unlimited approval (MaxUint256) when the allowance is short; confirmed before the fill is sent.
  private static func approveIfNeeded(quote: SwapQuote, owner: String, spender: String, network: TransferNetwork,
                                      fee: TransferSigner.Fee, signer: PolymarketSigner) async throws {
    guard try await needsApproval(quote: quote, owner: owner, spender: spender, rpc: network.rpc),
          let approval = approveData(spender: spender) else { return }
    let hash = try await send(to: quote.sellTokenAddress, value: "0", data: approval, owner: owner, network: network, fee: fee,
                              padding: 1, signer: signer, fallbackGasLimit: PolymarketDepositGasLimit.basicApproval)
    try await SwapSigner.waitForReceipt(hash, rpc: network.rpc)
  }

  /// getReferrerCode: `keccak256(utf8(referrer))` bytes 0...3.
  private static func referrerCode() -> Data {
    Data(Hash.keccak256(data: Data(PolymarketDepositConfig.referrer.utf8)).prefix(4))
  }

  /// Signs and broadcasts one call. Gas is `estimateGas * padding`; when estimation fails only calls with a
  /// `fallbackGasLimit` (quote default gas limit) proceed, like the swap and bridge actions.
  private static func send(to: String, value: String, data: Data, owner: String, network: TransferNetwork, fee: TransferSigner.Fee,
                           padding: Decimal, signer: PolymarketSigner, fallbackGasLimit: Int? = nil) async throws -> String {
    guard let wei = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")) else { throw PolymarketDepositError.invalidQuote }
    let limit: Int
    do {
      let estimate = try await network.rpc.estimateGas(from: owner, to: to, value: wei, data: data)
      limit = NSDecimalNumber(decimal: AmountFormatting.round(estimate * padding, places: 0)).intValue
    } catch {
      guard let fallbackGasLimit else { throw error }
      limit = fallbackGasLimit
    }
    let nonce = try await network.rpc.nonce(address: owner)
    let input = try TransferSigner.contractCallInput(to: to, valueWei: value, data: data, fee: fee, gasLimit: limit, nonce: nonce,
                                                     chainId: network.chainID)
    return try await network.rpc.sendRawTransaction(signedHex: signer.sign(input))
  }
}

// MARK: - Post-submit work

/// createPolymarketDepositSubmission.ts `handlePolymarketDepositSubmitted`, run after the deposit sheet has been dismissed
/// (useDepositHandler.ts fire-and-forget `onSubmitted`), plus `scheduleRefreshAfterExecution` (useDepositHandler.ts:476-520).
@MainActor
enum PolymarketDepositFinalizer {
  private static let pollTimeout: Duration = .seconds(60)
  private static let balancePollInterval: Duration = .seconds(3)
  private static let balanceOf = "0x70a08231"

  /// USDC.e balance of `address` in raw units (getPolygonUsdcBalance).
  static func usdcBalance(of address: String) async throws -> Decimal {
    guard let rpc = TransferNetwork.broadcasting(chainId: PolymarketDepositConfig.polygonChainID)?.rpc,
          AddressValidation.looksLikeAddress(address) else { throw PolymarketDepositError.unsupportedNetwork }
    let argument = String(repeating: "0", count: 24) + address.dropFirst(2).lowercased()
    let result = try await rpc.ethCall(to: PolymarketDepositConfig.usdcAddress, data: balanceOf + argument)
    guard let value = Decimal(hexQuantity: result) else { throw RPCError.badResponse }
    return value
  }

  /// Starts the unstructured finalization; it outlives the sheet. Both tasks log failures like the RN `.catch(logger)` handlers.
  static func start(submission: PolymarketDepositExecutor.Submission, wallet: PolymarketWalletDescriptor, baseline: Decimal,
                    expectedMinimum: String, signer: PolymarketSigner?, refresh: @escaping @MainActor () async -> Void) {
    Task { @MainActor in
      await scheduleRefreshes(submission: submission, refresh: refresh)
    }
    Task { @MainActor in
      do {
        try await finalize(submission: submission, wallet: wallet, baseline: baseline, expectedMinimum: expectedMinimum,
                           signer: signer, refresh: refresh)
      } catch {
        Log.error("[polymarket] onSubmitted error: \(error.localizedDescription)")
      }
    }
  }

  /// scheduleRefreshAfterExecution -> dispatchRefreshesAfterConfirmation: wait for the source transaction, then refresh at each delay.
  private static func scheduleRefreshes(submission: PolymarketDepositExecutor.Submission, refresh: @escaping @MainActor () async -> Void) async {
    _ = await waitForConfirmation(submission, timeout: .seconds(120))
    for delay in PolymarketDepositConfig.refreshDelays {
      Task { @MainActor in
        try? await Task.sleep(for: delay)
        await refresh()
      }
    }
  }

  private static func finalize(submission: PolymarketDepositExecutor.Submission, wallet: PolymarketWalletDescriptor, baseline: Decimal,
                               expectedMinimum: String, signer: PolymarketSigner?, refresh: @escaping @MainActor () async -> Void) async throws {
    // useDepositHandler: `expectedRawTargetAmount === '0'` -> log and stop.
    guard expectedMinimum != "0" else {
      Log.error("[polymarket] Expected target amount is 0")
      return
    }
    _ = await waitForConfirmation(submission, timeout: pollTimeout)
    let balance = try await waitForBalanceIncrease(of: wallet.address, above: baseline)
    try await wrapUSDC(balance, wallet: wallet, signer: signer)
    await PolymarketClob.syncCollateralBalance(wallet: wallet, signer: signer)
    await refresh()
  }

  /// waitForSubmittedDeposit: provider.waitForTransaction(hash, 1, 1 minute); timeouts only warn. Returns whether it mined.
  private static func waitForConfirmation(_ submission: PolymarketDepositExecutor.Submission, timeout: Duration) async -> Bool {
    if let executionID = submission.managedExecutionID, let relay = submission.relay {
      do {
        try await relay.waitForConfirmation(executionId: executionID)
        return true
      } catch {
        Log.warn("[polymarket] Managed deposit confirmation failed: \(error.localizedDescription)")
        return false
      }
    }
    guard let hash = submission.hash, let rpc = TransferNetwork.broadcasting(chainId: submission.confirmationChainID)?.rpc else { return false }
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
      if let receipt = try? await rpc.transactionReceipt(hash: hash) { return receipt.status }
      try? await Task.sleep(for: .seconds(2))
    }
    Log.warn("[polymarket] Deposit confirmation wait timed out before wrapping: \(submission.hash)")
    return false
  }

  /// waitForUsdcBalanceIncrease: poll every 3s for up to 1 minute.
  private static func waitForBalanceIncrease(of address: String, above baseline: Decimal) async throws -> Decimal {
    let deadline = ContinuousClock.now + pollTimeout
    while ContinuousClock.now < deadline {
      if let balance = try? await usdcBalance(of: address), balance > baseline { return balance }
      try await Task.sleep(for: balancePollInterval)
    }
    throw PolymarketDepositError.timedOut
  }

  /// wrapUsdcToPusd (polymarket/utils/collateral.ts:84-100): approve USDC.e to the collateral onramp when allowance is short,
  /// then `wrap(USDC.e, proxy, amount)`, both executed by the Polymarket wallet through the relayer.
  private static func wrapUSDC(_ amount: Decimal, wallet: PolymarketWalletDescriptor, signer: PolymarketSigner?) async throws {
    guard let rpc = TransferNetwork.broadcasting(chainId: PolymarketDepositConfig.polygonChainID)?.rpc,
          let target = Data(hexString: String(PolymarketDepositConfig.collateralOnramp.dropFirst(2))), target.count == 20,
          let asset = Data(hexString: String(PolymarketDepositConfig.usdcAddress.dropFirst(2))),
          let recipient = Data(hexString: String(wallet.address.dropFirst(2))), recipient.count == 20 else {
      throw PolymarketDepositError.unsupportedNetwork
    }
    var raw = amount
    var whole = Decimal()
    NSDecimalRound(&whole, &raw, 0, .down)
    let units = AmountFormatting.plainString(whole)
    let bytes = Data.bigEndianDecimal(units)
    guard bytes.count <= 32 else { throw PolymarketDepositError.invalidQuote }

    var calls: [PolymarketCall] = []
    if try await PolymarketDepositExecutor.needsApproval(token: PolymarketDepositConfig.usdcAddress, owner: wallet.address,
                                                         spender: PolymarketDepositConfig.collateralOnramp, amount: units, rpc: rpc),
       let approval = PolymarketDepositExecutor.approveData(spender: PolymarketDepositConfig.collateralOnramp) {
      calls.append(PolymarketCall(to: PolymarketDepositConfig.usdcAddress, data: "0x" + approval.hexString, value: "0"))
    }
    // wrap(address _asset, address _to, uint256 _amount)
    let wrap = EthereumAbiFunction(name: "wrap")
    _ = wrap.addParamAddress(val: asset, isOutput: false)
    _ = wrap.addParamAddress(val: recipient, isOutput: false)
    _ = wrap.addParamUInt256(val: bytes, isOutput: false)
    calls.append(PolymarketCall(to: PolymarketDepositConfig.collateralOnramp, data: "0x" + EthereumAbi.encode(fn: wrap).hexString, value: "0"))
    _ = try await PolymarketRelayer.execute(wallet: wallet, calls: calls, description: "wrap USDC.e to pUSD", signer: signer)
  }
}
