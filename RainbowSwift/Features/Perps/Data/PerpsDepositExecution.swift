// Port of src/features/perps/depositConfig.ts
// and src/systems/funding/{stores/createDepositQuoteStore.ts,execution/depositRapExecution.ts,execution/prepareSponsoredDepositExecution.ts}.
import Foundation

struct PerpsDepositExecution {
  // constants.ts:19 uses a pseudo chain ID; 1337 is also Anvil's EVM chain ID.
  static let hypercoreChainID = 1337
  static let hypercoreUSDC = "0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE"

  struct Quote {
    fileprivate let swap: SwapQuote
    fileprivate let address: String
    fileprivate let sellToken: String
    fileprivate let sellAmount: String
    fileprivate let chainID: Int
    var receiveAmount: String { swap.buyAmount }
  }

  struct Review {
    fileprivate let quote: Quote
    fileprivate let sponsored: SponsoredCallsReview?
    var isSponsored: Bool { sponsored != nil }
  }

  enum Result {
    case wallet(hash: String)
    case sponsored(ManagedExecutionStatus)
  }

  /// The amount is already in source-token base units, as in createDepositQuoteStore.
  func quote(account: Account, chainID: Int, sellToken: String, sellAmount: String, currency: String) async throws -> Quote {
    guard chainID != Self.hypercoreChainID,
          !sellAmount.isEmpty, sellAmount.allSatisfy({ $0 >= "0" && $0 <= "9" }),
          sellAmount.contains(where: { $0 != "0" }) else { throw SwapExecutionError.invalidQuote }
    let request = SwapQuoteRequest(chainId: chainID, toChainId: Self.hypercoreChainID,
      fromAddress: account.address, sellTokenAddress: sellToken, buyTokenAddress: Self.hypercoreUSDC,
      sellAmount: sellAmount, buyAmount: nil, slippage: "1", currency: currency,
      feePercentageBasisPoints: 0, refuel: true)
    let quote = try await FundingQuoteClient().quote(request, recipient: account.address)
    _ = try SwapSigner.prepare(quote)
    return Quote(swap: quote, address: account.address, sellToken: sellToken, sellAmount: sellAmount, chainID: chainID)
  }
  func gasLimit(_ quote: Quote) async -> Int {
    let swap = quote.swap
    let routeLimit = swap.routes?.first?.userTxs?.first?.gasFees?.gasLimit.flatMap(Int.init)
    let networks = BackendNetworksStore.currentNetworks
    let basic = networks.first { $0.id == quote.chainID }?.gasUnits?.basic?.swap.flatMap(Int.init) ?? 200_000
    let fallback = routeLimit ?? swap.defaultGasLimit.flatMap(Int.init) ?? FundingDepositGasLimit.fallback(swapLimit: basic)
    guard let network = TransferNetwork.broadcasting(chainId: quote.chainID) else { return fallback }

    if swap.allowanceNeeded == true {
      guard let spender = swap.allowanceTarget, AddressValidation.looksLikeAddress(spender),
            let approvalData = GasPolicy.approveData(spender: spender) else { return fallback }
      let approval = (try? await network.rpc.estimateGas(from: quote.address, to: quote.sellToken, value: nil, data: approvalData))
        .map { NSDecimalNumber(decimal: $0).intValue } ?? GasPolicy.basicApproval
      let swapLimit = await GasSimulation.approvalOverrideLimit(rpc: network.rpc, chainID: quote.chainID, from: quote.address, token: quote.sellToken, amount: quote.sellAmount, spender: spender, data: swap.data)
      return approval + (swapLimit ?? fallback)
    }
    guard let call = try? SwapSigner.prepare(swap),
          let value = Decimal(string: call.value, locale: Locale(identifier: "en_US_POSIX")),
          let gas = try? await network.rpc.estimateGas(from: quote.address, to: call.to, value: value, data: call.data) else { return fallback }
    var padded = gas * Decimal(string: "1.1")!
    var rounded = Decimal()
    NSDecimalRound(&rounded, &padded, 0, .up)
    guard rounded > 0, rounded <= Decimal(Int.max) else { return fallback }
    return NSDecimalNumber(decimal: rounded).intValue
  }



  func prepare(_ quote: Quote, account: Account, remoteConfig: RemoteConfigStore, sponsor: Bool) async throws -> Review {
    guard !account.isReadOnly, account.address.caseInsensitiveCompare(quote.address) == .orderedSame,
          let network = TransferNetwork.broadcasting(chainId: quote.chainID) else { throw SwapExecutionError.unsupported }
    guard sponsor else { return Review(quote: quote, sponsored: nil) }
    guard let backend = BackendNetworksStore.currentNetworks.first(where: { $0.id == quote.chainID }),
          backend.sponsorshipEligible else { return Review(quote: quote, sponsored: nil) }
    do {
      let calls = try await SwapAtomicCalls.prepare(quote.swap, owner: account.address, network: network)
      let sponsored = try await DelegationExecutionService(remoteConfig: remoteConfig).prepareSponsoredCalls(account: account, network: backend, calls: calls)
      return Review(quote: quote, sponsored: sponsored)
    } catch {
      try Task.checkCancellation()
      // src/systems/funding/hooks/useDepositHandler.ts:482-490 falls back to unsponsored execution.
      Log.warn("[perps] sponsored prepared calls unavailable: \(error.localizedDescription)")
      return Review(quote: quote, sponsored: nil)
    }
  }

  @MainActor func execute(_ review: Review, account: Account, remoteConfig: RemoteConfigStore, fee: TransferSigner.Fee, gasLimit: UInt64) async throws -> Result {
    let quote = review.quote
    guard !account.isReadOnly, account.address.caseInsensitiveCompare(quote.address) == .orderedSame,
          try WalletService.shared.ethereumAddress().caseInsensitiveCompare(quote.address) == .orderedSame,
          let network = TransferNetwork.broadcasting(chainId: quote.chainID),
          quote.swap.sellTokenAddress.caseInsensitiveCompare(quote.sellToken) == .orderedSame,
          quote.swap.sellAmount == quote.sellAmount, quote.swap.targets(account.address) else { throw SwapExecutionError.invalidQuote }
    if let sponsored = review.sponsored {
      return .sponsored(try await DelegationExecutionService(remoteConfig: remoteConfig).execute(sponsored, wallet: .shared))
    }
    let execution = try await SwapSigner.execute(quote.swap, owner: account.address, network: network, fee: fee, gasLimitOverride: gasLimit)
    return .wallet(hash: execution.hash)
  }
}
