// Port of src/systems/funding/stores/createDepositGasStores.ts
// Port of src/systems/funding/stores/createDepositGasStores.ts: meteorology fetch + selectGasSuggestions (:305-327),
// gas-limit fetcher (:215-246), calculateGasFee (:395-411); raps/actions/swap.ts, unlock.ts and crosschainSwap.ts
// gas-limit estimation (estimateUnlockAndSwap, estimateUnlockAndCrosschainSwap, estimateApprove);
// features/gas/utils/parseGas.ts buildGasParams.
import Foundation
import WalletCore


// MARK: - Gas limit

enum PolymarketDepositGasLimit {
  /// raps/utils.ts SWAP_GAS_PADDING
  private static let swapPadding = Decimal(string: "1.1")!
  /// getFallbackGasLimitForTrade: basic swap units * EXTRA_GAS_PADDING (1.5).
  private static func fallback(chainID: Int) -> Int { GasPolicy.defaultSwapLimit(chainID: chainID) * 3 / 2 }

  /// getDefaultGasLimit (createDepositGasStores.ts:380-382): gasUnits.basic_swap for the chain, mainnet's otherwise.
  static func defaultLimit(chainID: Int) -> Int { GasPolicy.defaultSwapLimit(chainID: chainID) }

  /// Gas used to display the fee and to pick a source-asset max: estimateUnlockAndSwap / estimateUnlockAndCrosschainSwap /
  /// a plain ERC-20 transfer. Falls back to the RN defaults when estimation fails.
  static func estimate(plan: FundingDepositPlan, owner: String, recipient: String, asset: WalletAsset) async -> Int {
    let chainID = asset.chainId
    guard let rpc = TransferNetwork.broadcasting(chainId: chainID)?.rpc else { return fallback(chainID: chainID) }
    switch plan {
    case .transfer(let amount):
      guard let data = try? TransferSigner.erc20TransferData(to: recipient, amountUnits: amount),
            let gas = try? await rpc.estimateGas(from: owner, to: asset.address, value: nil, data: data) else { return GasPolicy.basicApproval }
      return padded(gas, by: Decimal(string: "1.2")!)
    case .swap(let quote):
      let approval = await approvalGas(quote: quote, owner: owner, rpc: rpc)
      if let approval {
        // Trace-based estimation exists only on mainnet (CHAIN_IDS_WITH_TRACE_SUPPORT): other chains use the quote default.
        return approval + (quote.defaultGasLimit.flatMap(Int.init) ?? fallback(chainID: chainID))
      }
      guard let call = try? SwapSigner.prepare(quote), let value = Decimal(string: call.value, locale: Locale(identifier: "en_US_POSIX")),
            let gas = try? await rpc.estimateGas(from: owner, to: call.to, value: value, data: call.data) else {
        return quote.defaultGasLimit.flatMap(Int.init) ?? fallback(chainID: chainID)
      }
      return padded(gas, by: swapPadding)
    case .bridge(let quote, let routes):
      let routeDefault = routes.firstRouteGasLimit ?? quote.defaultGasLimit.flatMap(Int.init) ?? fallback(chainID: chainID)
      let approval = await approvalGas(quote: quote, owner: owner, rpc: rpc)
      if let approval { return approval + routeDefault }
      guard let target = quote.to, let hex = quote.data, let data = Data(hexString: hex.hasPrefix("0x") ? String(hex.dropFirst(2)) : hex),
            let value = Decimal(string: quote.value ?? "0", locale: Locale(identifier: "en_US_POSIX")),
            let gas = try? await rpc.estimateGas(from: owner, to: target, value: value, data: data) else { return routeDefault }
      return padded(gas, by: swapPadding)
    }
  }

  /// nil when no approval is needed; otherwise estimateApprove (falls back to basic_approval).
  private static func approvalGas(quote: SwapQuote, owner: String, rpc: EthereumRPC) async -> Int? {
    guard let spender = PolymarketDepositExecutor.allowanceTarget(for: quote),
          (try? await PolymarketDepositExecutor.needsApproval(quote: quote, owner: owner, spender: spender, rpc: rpc)) != false else { return nil }
    let data = GasPolicy.approveData(spender: spender)
    guard let data, let gas = try? await rpc.estimateGas(from: owner, to: quote.sellTokenAddress, value: nil, data: data) else { return GasPolicy.basicApproval }
    return NSDecimalNumber(decimal: gas).intValue
  }

  private static func padded(_ gas: Decimal, by padding: Decimal) -> Int {
    NSDecimalNumber(decimal: AmountFormatting.round(gas * padding, places: 0)).intValue
  }
}

