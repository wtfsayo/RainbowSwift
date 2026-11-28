// Port of src/features/perps/depositConfig.ts
// and src/systems/funding/{stores/createDepositQuoteStore.ts,execution/depositRapExecution.ts,execution/prepareSponsoredDepositExecution.ts}.
import Foundation

struct PerpsDepositExecution {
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
    var receiveAmount: String { quote.receiveAmount }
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
    let quote = try await SwapQuoteClient().quote(request)
    guard quote.chainId == chainID, quote.swapType == "cross-chain",
          quote.from.caseInsensitiveCompare(account.address) == .orderedSame,
          quote.sellTokenAddress.caseInsensitiveCompare(sellToken) == .orderedSame,
          quote.buyTokenAddress.caseInsensitiveCompare(Self.hypercoreUSDC) == .orderedSame,
          quote.sellAmount == sellAmount, quote.targets(account.address) else { throw SwapExecutionError.invalidQuote }
    _ = try SwapSigner.prepare(quote)
    return Quote(swap: quote, address: account.address, sellToken: sellToken, sellAmount: sellAmount, chainID: chainID)
  }
  func gasLimit(_ quote: Quote, asset: WalletAsset) async -> Int {
    let swap = quote.swap
    let routeLimit = swap.routes?.first?.userTxs?.first?.gasFees?.gasLimit.flatMap(Int.init)
    let networks = (try? BackendNetworksClient.bundledNetworks()) ?? []
    let basic = networks.first { $0.id == quote.chainID }?.gasUnits?.basic?.swap.flatMap(Int.init) ?? 200_000
    let fallback = routeLimit ?? swap.defaultGasLimit.flatMap(Int.init) ?? basic * 3 / 2
    guard let network = TransferNetwork.broadcasting(chainId: quote.chainID) else { return fallback }

    if swap.allowanceNeeded == true {
      guard let spender = swap.allowanceTarget, AddressValidation.looksLikeAddress(spender),
            let approvalData = GasPolicy.approveData(spender: spender) else { return fallback }
      let approval = (try? await network.rpc.estimateGas(from: quote.address, to: quote.sellToken, value: nil, data: approvalData))
        .map { NSDecimalNumber(decimal: $0).intValue } ?? GasPolicy.basicApproval
      let swapLimit = GasSimulation.supportsApprovalOverride(chainID: quote.chainID) ? await fakeApprovalGas(quote, spender: spender, endpoint: network.rpc.endpoint) : nil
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

  private func fakeApprovalGas(_ quote: Quote, spender: String, endpoint: URL) async -> Int? {
    guard let spenderBytes = Data(hexString: String(spender.dropFirst(2))), spenderBytes.count == 20,
          let block = try? await rpc(endpoint, method: "eth_blockNumber", params: []) as? String,
          let number = Int(block.dropFirst(2), radix: 16), number >= 20 else { return nil }
    let amount = Data.bigEndianDecimal(quote.sellAmount)
    guard amount.count <= 32 else { return nil }
    let approval = Data([0x09, 0x5e, 0xa7, 0xb3]) + Data(repeating: 0, count: 12) + spenderBytes
      + Data(repeating: 0, count: 32 - amount.count) + amount
    let traceParams: [Any] = [["data": "0x" + approval.hexString, "from": quote.address, "to": quote.sellToken, "value": "0x0"],
                              ["stateDiff"], "0x" + String(number - 20, radix: 16)]
    guard let trace = try? await rpc(endpoint, method: "trace_call", params: traceParams) as? [String: Any],
          let state = trace["stateDiff"] as? [String: Any],
          let token = state.first(where: { $0.key.caseInsensitiveCompare(quote.sellToken) == .orderedSame })?.value as? [String: Any],
          let storage = token["storage"] as? [String: Any], let slot = storage.keys.first,
          let data = quote.swap.data else { return nil }
    let amountHex = amount.hexString.drop(while: { $0 == "0" })
    let override: [String: Any] = [quote.sellToken: ["stateDiff": [slot: "0x" + (amountHex.isEmpty ? "0" : String(amountHex))]]]
    var low = 4, high = 20
    var best: Int?
    while low <= high {
      let middle = (low + high) / 2
      let gas = middle * 50_000
      let call: [String: Any] = ["data": data, "from": quote.address, "gas": "0x" + String(gas, radix: 16),
                                 "gasPrice": "0x174876e800", "to": spender, "value": "0x0"]
      if (try? await rpc(endpoint, method: "eth_call", params: [call, "latest", override])) != nil {
        best = gas
        high = middle - 1
      } else { low = middle + 1 }
    }
    guard let best, best > 200_000 else { return nil }
    return best
  }

  private func rpc(_ endpoint: URL, method: String, params: [Any]) async throws -> Any {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": method, "params": params])
    let (data, _) = try await URLSession.shared.data(for: request)
    guard let response = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          response["error"] == nil, let result = response["result"], !(result is NSNull) else { throw RPCError.badResponse }
    return result
  }


  func prepare(_ quote: Quote, account: Account, remoteConfig: RemoteConfigStore, sponsor: Bool) async throws -> Review {
    guard !account.isReadOnly, account.address.caseInsensitiveCompare(quote.address) == .orderedSame,
          let network = TransferNetwork.broadcasting(chainId: quote.chainID) else { throw SwapExecutionError.unsupported }
    guard sponsor, let backend = (try? BackendNetworksClient.bundledNetworks())?.first(where: { $0.id == quote.chainID }),
          backend.sponsorshipEligible else { return Review(quote: quote, sponsored: nil) }
    do {
      let calls = try await SwapAtomicCalls.prepare(quote.swap, owner: account.address, network: network)
      let sponsored = try await DelegationExecutionService(remoteConfig: remoteConfig).prepareSponsoredCalls(account: account, network: backend, calls: calls)
      return Review(quote: quote, sponsored: sponsored)
    } catch {
      try Task.checkCancellation()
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
