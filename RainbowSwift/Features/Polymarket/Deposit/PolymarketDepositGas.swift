// Port of src/systems/funding/stores/createDepositGasStores.ts
// Port of src/systems/funding/stores/createDepositGasStores.ts: meteorology fetch + selectGasSuggestions (:305-327),
// gas-limit fetcher (:215-246), calculateGasFee (:395-411); raps/actions/swap.ts, unlock.ts and crosschainSwap.ts
// gas-limit estimation (estimateUnlockAndSwap, estimateUnlockAndCrosschainSwap, estimateApprove);
// features/gas/utils/parseGas.ts buildGasParams.
import Foundation
import WalletCore

/// GasSpeed without `custom`: the deposit menu lists only the speeds meteorology suggests (createDepositGasStores.ts:305-327).
enum PolymarketDepositGasSpeed: String, CaseIterable {
  case normal, fast, urgent

  /// gasUtils.SWAP_GAS_ICONS symbols.
  var symbol: String {
    switch self {
    case .normal: "stopwatch"
    case .fast: "bolt.fill"
    case .urgent: "flame.fill"
    }
  }
}

/// Fee model by speed. EIP-1559: `maxBaseFee = baseFeeSuggestion`, tip by speed; legacy: gasPrice by speed.
struct PolymarketDepositGasSuggestions {
  enum Model {
    case eip1559(baseFee: Decimal, priority: [PolymarketDepositGasSpeed: Decimal])
    case legacy([PolymarketDepositGasSpeed: Decimal])
  }

  let model: Model

  /// Max gas price per gas unit in wei (calculateMaxGasFeeWorklet).
  func maxFeePerGas(_ speed: PolymarketDepositGasSpeed) -> Decimal {
    switch model {
    case .eip1559(let baseFee, let priority): baseFee + (priority[speed] ?? 0)
    case .legacy(let prices): prices[speed] ?? 0
    }
  }

  var isEIP1559: Bool {
    if case .eip1559 = model { return true }
    return false
  }

  /// buildGasParams: `{ maxFeePerGas, maxPriorityFeePerGas }` or `{ gasPrice }`.
  func fee(_ speed: PolymarketDepositGasSpeed) -> TransferSigner.Fee {
    switch model {
    case .eip1559(_, let priority):
      return .eip1559(maxFee: AmountFormatting.plainString(maxFeePerGas(speed)), priorityFee: AmountFormatting.plainString(priority[speed] ?? 0))
    case .legacy:
      return .legacy(AmountFormatting.plainString(maxFeePerGas(speed)))
    }
  }

  /// GasMenu.tsx getEstimatedFeeRangeInGwei
  func rangeDescription(_ speed: PolymarketDepositGasSpeed) -> String {
    let gwei = Decimal(1_000_000_000)
    switch model {
    case .legacy:
      return "\(AmountFormatting.plainString(AmountFormatting.round(maxFeePerGas(speed) / gwei, places: 0))) Gwei"
    case .eip1559(let baseFee, let priority):
      let maximum = AmountFormatting.round(maxFeePerGas(speed) / gwei, places: 0)
      let minimum = AmountFormatting.round((baseFee + (priority[speed] ?? 0)) / gwei, places: 0)
      return "\(AmountFormatting.plainString(minimum)) - \(AmountFormatting.plainString(maximum)) Gwei"
    }
  }

  /// rainbowMeteorologyGetData (features/gas/utils/gasFees.ts:29-37): `/meteorology/v1/gas/<chain name>`.
  static func fetch(chainID: Int) async throws -> PolymarketDepositGasSuggestions {
    guard let base = URL(string: Env.metadataBaseURL), let name = TransferNetwork.chainName(chainID) else { throw RPCError.badResponse }
    let (data, response) = try await URLSession.shared.data(from: base.appendingPathComponent("meteorology/v1/gas/\(name)"))
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let payload = root["data"] as? [String: Any] else { throw RPCError.badResponse }
    func decimal(_ value: Any?) -> Decimal? {
      if let string = value as? String { return Decimal(string: string, locale: Locale(identifier: "en_US_POSIX")) }
      return (value as? NSNumber).map { Decimal($0.doubleValue) }
    }
    // isLegacyMeteorologyFeeData: meta.feeType first, then payload shape.
    let feeType = (root["meta"] as? [String: Any])?["feeType"] as? String
    let isLegacy = feeType == "legacy" || (feeType != "eip1559" && payload["legacy"] != nil && payload["baseFeeSuggestion"] == nil)
    if isLegacy {
      guard let legacy = payload["legacy"] as? [String: Any],
            let fast = decimal(legacy["fastGasPrice"]), let propose = decimal(legacy["proposeGasPrice"]),
            let safe = decimal(legacy["safeGasPrice"]) else { throw RPCError.badResponse }
      let gwei = Decimal(1_000_000_000)
      func wei(_ value: Decimal) -> Decimal { AmountFormatting.round(value * gwei, places: 0) }
      return PolymarketDepositGasSuggestions(model: .legacy([.normal: wei(safe), .fast: wei(propose), .urgent: wei(fast)]))
    }
    guard let baseFee = decimal(payload["baseFeeSuggestion"]),
          let tips = payload["maxPriorityFeeSuggestions"] as? [String: Any],
          let normal = decimal(tips["normal"]), let fast = decimal(tips["fast"]), let urgent = decimal(tips["urgent"]) else {
      throw RPCError.badResponse
    }
    return PolymarketDepositGasSuggestions(model: .eip1559(baseFee: baseFee, priority: [.normal: normal, .fast: fast, .urgent: urgent]))
  }
}

// MARK: - Gas limit

enum PolymarketDepositGasLimit {
  /// gasUnits.basic_swap (features/gas/utils/gasUnits.ts:7-18).
  private static let basicSwap: [Int: Int] = [1: 200_000, 42161: 350_000, 10: 350_000, 8453: 350_000, 7777777: 1_000_000,
                                              56: 600_000, 137: 600_000, 43114: 350_000, 666666666: 350_000, 81457: 300_000]
  /// gasUnits.basic_approval
  static let basicApproval = 55_000
  /// raps/utils.ts SWAP_GAS_PADDING
  private static let swapPadding = Decimal(string: "1.1")!
  /// getFallbackGasLimitForTrade: basic swap units * EXTRA_GAS_PADDING (1.5).
  private static func fallback(chainID: Int) -> Int { (basicSwap[chainID] ?? 200_000) * 3 / 2 }

  /// getDefaultGasLimit (createDepositGasStores.ts:380-382): gasUnits.basic_swap for the chain, mainnet's otherwise.
  static func defaultLimit(chainID: Int) -> Int { basicSwap[chainID] ?? 200_000 }

  /// Gas used to display the fee and to pick a source-asset max: estimateUnlockAndSwap / estimateUnlockAndCrosschainSwap /
  /// a plain ERC-20 transfer. Falls back to the RN defaults when estimation fails.
  static func estimate(plan: PolymarketDepositPlan, owner: String, recipient: String, asset: WalletAsset) async -> Int {
    let chainID = asset.chainId
    guard let rpc = TransferNetwork.broadcasting(chainId: chainID)?.rpc else { return fallback(chainID: chainID) }
    switch plan {
    case .transfer(let amount):
      guard let data = try? TransferSigner.erc20TransferData(to: recipient, amountUnits: amount),
            let gas = try? await rpc.estimateGas(from: owner, to: asset.address, value: nil, data: data) else { return basicApproval }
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
    let data = PolymarketDepositExecutor.approveData(spender: spender)
    guard let data, let gas = try? await rpc.estimateGas(from: owner, to: quote.sellTokenAddress, value: nil, data: data) else { return basicApproval }
    return NSDecimalNumber(decimal: gas).intValue
  }

  private static func padded(_ gas: Decimal, by padding: Decimal) -> Int {
    NSDecimalNumber(decimal: AmountFormatting.round(gas * padding, places: 0)).intValue
  }
}

// MARK: - Native price

/// createExternalTokenStore.ts: the chain's native asset price in USD, from wallet holdings or the metadata API.
enum PolymarketDepositNativePrice {
  static func fetch(chainID: Int) async -> Double? {
    guard let native = (try? BackendNetworksClient.bundledNetworks())?.first(where: { $0.id == chainID })?.nativeAsset,
          let url = URL(string: Env.metadataGraphQLURL) else { return nil }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { price { value } } }"
    let body: [String: Any] = [
      "query": query, "operationName": "externalToken",
      "variables": ["address": native.address, "chainId": chainID, "currency": "USD"] as [String: Any],
    ]
    request.httpBody = try? JSONSerialization.data(withJSONObject: body)
    guard let (data, response) = try? await URLSession.shared.data(for: request),
          (response as? HTTPURLResponse)?.statusCode == 200,
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let payload = object["data"] as? [String: Any], let token = payload["token"] as? [String: Any],
          let price = token["price"] as? [String: Any] else { return nil }
    return (price["value"] as? NSNumber)?.doubleValue ?? Double(price["value"] as? String ?? "")
  }
}
