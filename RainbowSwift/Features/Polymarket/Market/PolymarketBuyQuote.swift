// Port of src/features/polymarket/screens/polymarket-new-position-sheet/utils/calculateBuyOrderExecution.ts
// Polymarket buy quote math, plus:
//   src/features/polymarket/utils/orderBookFills.ts
//   src/features/polymarket/utils/fees.ts
//   src/features/polymarket/utils/polymarketTradeFee.ts
//   src/features/polymarket/stores/polymarketFeeInfoStore.ts (fetcher)
//   src/features/polymarket/screens/polymarket-new-position-sheet/hooks/useOrderValidation.ts
//   @polymarket/clob-client-v2 1.2.0 `adjustBuyAmountForFees`
//   src/framework/core/safeMath.ts (the exact 20-decimal BigInt string math used by the fee helpers)
//
// Order book orientation matches the CLOB `/book` response used by RN: the best price of each side is the
// LAST level (asks descending, bids ascending). Levels are consumed from the end of the array.
import Foundation

// MARK: - Public API

typealias PolymarketOrderBookLevel = PolymarketOrderBook.Level

/// RN `PolymarketFeeInfo`.
struct PolymarketFeeInfo: Equatable {
  var minimumOrderSize: Double
  var platformFeeExponent: Double
  var platformFeeRate: Double

  /// RN `EMPTY_POLYMARKET_FEE_INFO`.
  static let empty = PolymarketFeeInfo(minimumOrderSize: PolymarketFees.defaultMinimumOrderSizeUsd, platformFeeExponent: 0, platformFeeRate: 0)
}

/// RN `BuyOrderExecution`. Every value is the same JS-formatted string RN produces.
struct PolymarketBuyOrderExecution: Equatable {
  var averagePrice: String
  var worstPrice: String
  var fee: String
  var orderSpendCap: String
  var rainbowFee: String
  var tokensBought: String
  var hasInsufficientLiquidity: Bool
  var hasNoLiquidityAtMarketPrice: Bool
  var isQuoteReady: Bool
  var spread: String
  var minBuyAmountUsd: String
  var bestPrice: String

  /// RN `EMPTY_EXECUTION`.
  static let empty = PolymarketBuyOrderExecution(
    averagePrice: "0", worstPrice: "0", fee: "0", orderSpendCap: "0", rainbowFee: "0", tokensBought: "0",
    hasInsufficientLiquidity: false, hasNoLiquidityAtMarketPrice: false, isQuoteReady: false,
    spread: "0", minBuyAmountUsd: "0", bestPrice: "0")

  /// RN `hasBlockedLiquidity` in PolymarketNewPositionSheet.
  var hasBlockedLiquidity: Bool { hasNoLiquidityAtMarketPrice || hasInsufficientLiquidity }

  /// RN `useNewPositionForm`: `executionMinBuyAmountUsd === '0' ? '1' : executionMinBuyAmountUsd`.
  var formMinBuyAmountUsd: String { minBuyAmountUsd == "0" ? "1" : minBuyAmountUsd }
}

/// RN `OrderValidation` from `useOrderValidation`.
struct PolymarketBuyOrderValidation: Equatable {
  var isAboveMax: Bool
  var isBelowMin: Bool
  var isValid: Bool
  var maxAmount: String
  var minAmount: String
}

/// Entry points for the new-position (buy) form.
///
/// Usage:
///   let quote = PolymarketBuyOrderQuote.calculate(feeInfo: feeInfo, orderBook: book, buyAmountUsd: buyAmount)
///   let validation = PolymarketBuyOrderQuote.validate(buyAmount: buyAmount, availableBalance: balance,
///                                                      minBuyAmountUsd: quote.formMinBuyAmountUsd)
///   let canSubmit = PolymarketBuyOrderQuote.canSubmit(validation: validation, execution: quote)
///   let feeInfo = try await PolymarketFeeInfoStore.shared.feeInfo(conditionID: conditionID)
enum PolymarketBuyOrderQuote {
  /// RN `calculateBuyOrderExecution`. Returns `.empty` until both the order book and the fee info exist.
  /// If a level/amount produces a non-numeric value (which makes RN's safeMath throw), `.empty` is returned.
  static func calculate(feeInfo: PolymarketFeeInfo?, orderBook: PolymarketOrderBook?, buyAmountUsd: String) -> PolymarketBuyOrderExecution {
    guard let orderBook, let feeInfo else { return .empty }
    do {
      return try calculateThrowing(feeInfo: feeInfo, asks: orderBook.asks, bids: orderBook.bids, buyAmountUsd: buyAmountUsd)
    } catch {
      return .empty
    }
  }

  /// RN `useOrderValidation` (`greaterThanWorklet(buyAmount, max)` / `lessThanWorklet(buyAmount, min)`).
  /// A non-numeric operand (RN would throw) is never valid.
  static func validate(buyAmount: String, availableBalance: String, minBuyAmountUsd: String) -> PolymarketBuyOrderValidation {
    let above = try? SafeMath.greaterThan(buyAmount, availableBalance)
    let below = try? SafeMath.lessThan(buyAmount, minBuyAmountUsd)
    let isAboveMax = above ?? false
    let isBelowMin = below ?? true
    return PolymarketBuyOrderValidation(
      isAboveMax: isAboveMax, isBelowMin: isBelowMin,
      isValid: above != nil && below != nil && !isAboveMax && !isBelowMin,
      maxAmount: availableBalance, minAmount: minBuyAmountUsd)
  }

  /// RN `canSubmit = isValidOrderAmount && isQuoteReady && !hasBlockedLiquidity`.
  static func canSubmit(validation: PolymarketBuyOrderValidation, execution: PolymarketBuyOrderExecution) -> Bool {
    validation.isValid && execution.isQuoteReady && !execution.hasBlockedLiquidity
  }

  /// SDK `adjustBuyAmountForFees(amount, price, userUSDCBalance, feeRate, feeExponent, builderTakerFeeRate)` with no fee slippage.
  static func adjustBuyAmountForFees(amount: Double, price: Double, userUSDCBalance: Double, feeRate: Double, feeExponent: Double, builderTakerFeeRate: Double) -> Double {
    let effectivePlatformFeeRate = feeRate * pow(price * (1 - price), feeExponent) * (1 + 0.0 / 100)
    let feeBaseAmount = JSMath.min(amount, userUSDCBalance)
    let platformFee = feeBaseAmount / price * effectivePlatformFeeRate
    let builderFee = feeBaseAmount * builderTakerFeeRate
    if userUSDCBalance <= amount + platformFee + builderFee {
      return JSMath.max(userUSDCBalance - platformFee - builderFee, 0)
    }
    return amount
  }

  // MARK: Internals (RN calculateBuyOrderExecution.ts)

  private static let spendCapSearchPrecisionUsd = 1.0 / pow(10.0, Double(PolymarketFees.pusdDecimals))
  private static let noBuilderTakerFeeRate = 0.0
  private static let priceLimitStabilizationIterationLimit = 4
  private static let spendCapEpsilon = 1e-9

  private struct SpendCapQuote {
    var averagePrice: Double
    var feeAmountUsd: Double
    var hasInsufficientLiquidity: Bool
    var orderSpendCapUsd: Double
    var priceLimit: Double
    var rainbowFeeAmountUsd: Double
    var tokensBought: Double
    var totalSpendUsd: Double

    static let zero = SpendCapQuote(
      averagePrice: 0, feeAmountUsd: 0, hasInsufficientLiquidity: false, orderSpendCapUsd: 0,
      priceLimit: 0, rainbowFeeAmountUsd: 0, tokensBought: 0, totalSpendUsd: 0)
  }

  private static func calculateThrowing(feeInfo: PolymarketFeeInfo, asks: [PolymarketOrderBookLevel], bids: [PolymarketOrderBookLevel], buyAmountUsd: String) throws -> PolymarketBuyOrderExecution {
    let hasAskLiquidity = !asks.isEmpty
    let bestAskPrice = PolymarketOrderBookFills.bestPrice(asks)

    let execution = try resolveBuyExecution(asks: asks, buyAmountUsd: JSMath.number(buyAmountUsd), feeInfo: feeInfo)

    let minimumBuySpendUsd: Double
    if hasAskLiquidity {
      minimumBuySpendUsd = try calculateMinimumBuySpendUsd(bestAskPrice: JSMath.number(bestAskPrice), feeInfo: feeInfo)
    } else {
      minimumBuySpendUsd = PolymarketFees.defaultMinimumOrderSizeUsd
    }

    return PolymarketBuyOrderExecution(
      averagePrice: JSMath.string(execution.averagePrice),
      worstPrice: JSMath.string(execution.priceLimit),
      fee: SafeMath.trimTrailingZeros(try SafeMath.toFixed(JSMath.string(execution.feeAmountUsd), PolymarketFees.pusdDecimals)),
      orderSpendCap: JSMath.string(execution.orderSpendCapUsd),
      rainbowFee: JSMath.string(execution.rainbowFeeAmountUsd),
      tokensBought: JSMath.string(execution.tokensBought),
      hasInsufficientLiquidity: execution.hasInsufficientLiquidity,
      hasNoLiquidityAtMarketPrice: !hasAskLiquidity,
      isQuoteReady: execution.orderSpendCapUsd > 0 && execution.tokensBought > 0,
      spread: try PolymarketOrderBookFills.spread(asks: asks, bids: bids),
      minBuyAmountUsd: try roundUsdUpToCents(minimumBuySpendUsd),
      bestPrice: bestAskPrice)
  }

  private static func resolveBuyExecution(asks: [PolymarketOrderBookLevel], buyAmountUsd: Double, feeInfo: PolymarketFeeInfo) throws -> SpendCapQuote {
    if asks.isEmpty { return .zero }

    var bestExecution = try quoteBuySpendCap(asks: asks, feeInfo: feeInfo, spendCapUsd: 0)
    var lowSpendCapUsd = 0.0
    var highSpendCapUsd = JSMath.max(buyAmountUsd, 0)

    while highSpendCapUsd - lowSpendCapUsd > spendCapSearchPrecisionUsd {
      let spendCapUsd = (lowSpendCapUsd + highSpendCapUsd) / 2
      let execution = try quoteBuySpendCap(asks: asks, feeInfo: feeInfo, spendCapUsd: spendCapUsd)

      if execution.totalSpendUsd <= buyAmountUsd + spendCapEpsilon {
        bestExecution = execution
        lowSpendCapUsd = spendCapUsd
      } else {
        highSpendCapUsd = spendCapUsd
      }
    }

    return bestExecution
  }

  private static func quoteBuySpendCap(asks: [PolymarketOrderBookLevel], feeInfo: PolymarketFeeInfo, spendCapUsd: Double) throws -> SpendCapQuote {
    if spendCapUsd <= 0 { return .zero }

    let (sdkAdjustedOrderNotionalUsd, priceLimit) = resolveSdkAdjustedBuyOrderNotional(asks: asks, feeInfo: feeInfo, spendCapUsd: spendCapUsd)

    let execution = PolymarketOrderBookFills.simulateMarketFills(levels: asks, targetAmount: sdkAdjustedOrderNotionalUsd, targetType: .notionalUsd)
    let averagePrice = execution.totalShares > 0 ? execution.totalNotionalUsd / execution.totalShares : 0
    let providerFeeAmountUsd = try PolymarketFees.calculateFillFeesUsd(feeInfo: feeInfo, fills: execution.fills)
    let rainbowFeeAmountUsd = try JSMath.number(PolymarketTradeFee.calculateTradeFeeUsd(notionalUsd: JSMath.string(execution.totalNotionalUsd), price: JSMath.string(averagePrice)))
    let feeAmountUsd = providerFeeAmountUsd + rainbowFeeAmountUsd

    return SpendCapQuote(
      averagePrice: averagePrice, feeAmountUsd: feeAmountUsd,
      hasInsufficientLiquidity: execution.hasInsufficientLiquidity,
      orderSpendCapUsd: spendCapUsd, priceLimit: priceLimit,
      rainbowFeeAmountUsd: rainbowFeeAmountUsd, tokensBought: execution.totalShares,
      totalSpendUsd: execution.totalNotionalUsd + feeAmountUsd)
  }

  private static func resolveSdkAdjustedBuyOrderNotional(asks: [PolymarketOrderBookLevel], feeInfo: PolymarketFeeInfo, spendCapUsd: Double) -> (sdkAdjustedOrderNotionalUsd: Double, priceLimit: Double) {
    var priceLimit = findWorstAskPriceForNotional(asks, spendCapUsd)
    var sdkAdjustedOrderNotionalUsd = calculateSdkAdjustedBuyOrderNotionalUsd(feeInfo: feeInfo, priceLimit: priceLimit, spendCapUsd: spendCapUsd)

    // The SDK adjusts buy market order notional when userUSDCBalance is provided so the submitted order has
    // room for match-time taker fees. That adjusted notional can land on a different book level than the
    // original spend cap.
    for _ in 0..<priceLimitStabilizationIterationLimit {
      let nextPriceLimit = findWorstAskPriceForNotional(asks, sdkAdjustedOrderNotionalUsd)
      let nextSdkAdjustedOrderNotionalUsd = calculateSdkAdjustedBuyOrderNotionalUsd(feeInfo: feeInfo, priceLimit: nextPriceLimit, spendCapUsd: spendCapUsd)

      if priceLimit == nextPriceLimit {
        return (nextSdkAdjustedOrderNotionalUsd, nextPriceLimit)
      }

      priceLimit = nextPriceLimit
      sdkAdjustedOrderNotionalUsd = nextSdkAdjustedOrderNotionalUsd
    }

    return (sdkAdjustedOrderNotionalUsd, priceLimit)
  }

  private static func findWorstAskPriceForNotional(_ asks: [PolymarketOrderBookLevel], _ notionalUsd: Double) -> Double {
    PolymarketOrderBookFills.simulateMarketFills(levels: asks, targetAmount: notionalUsd, targetType: .notionalUsd).worstPrice
  }

  private static func calculateMinimumBuySpendUsd(bestAskPrice: Double, feeInfo: PolymarketFeeInfo) throws -> Double {
    let minimumNotionalUsd = JSMath.max(PolymarketFees.defaultMinimumOrderSizeUsd, feeInfo.minimumOrderSize)
    let minimumShares = minimumNotionalUsd / bestAskPrice

    return minimumNotionalUsd
      + PolymarketFees.calculateTakerFeeUsd(feeInfo: feeInfo, price: bestAskPrice, shares: minimumShares)
      + (try JSMath.number(PolymarketTradeFee.calculateTradeFeeUsd(notionalUsd: JSMath.string(minimumNotionalUsd), price: JSMath.string(bestAskPrice))))
  }

  private static func calculateSdkAdjustedBuyOrderNotionalUsd(feeInfo: PolymarketFeeInfo, priceLimit: Double, spendCapUsd: Double) -> Double {
    if priceLimit <= 0 { return 0 }

    return adjustBuyAmountForFees(
      amount: spendCapUsd, price: priceLimit, userUSDCBalance: spendCapUsd,
      feeRate: feeInfo.platformFeeRate, feeExponent: feeInfo.platformFeeExponent,
      builderTakerFeeRate: noBuilderTakerFeeRate)
  }

  private static func roundUsdUpToCents(_ value: Double) throws -> String {
    if value <= 0 { return "0" }
    return try SafeMath.div(SafeMath.ceil(SafeMath.mul(JSMath.string(value), "100")), "100")
  }
}

// MARK: - Order book fills (RN orderBookFills.ts)

struct PolymarketMarketFill: Equatable {
  var notionalUsd: Double
  var price: Double
  var shares: Double
}

struct PolymarketMarketFillSimulation: Equatable {
  var fills: [PolymarketMarketFill]
  var hasInsufficientLiquidity: Bool
  var remainingAmount: Double
  var totalNotionalUsd: Double
  var totalShares: Double
  var worstPrice: Double
}

enum PolymarketOrderBookFills {
  enum TargetType { case notionalUsd, shares }

  private static let executionEpsilon = 1e-9

  /// RN `simulateMarketFills`: walks `levels` from the last (best) level toward the first.
  static func simulateMarketFills(levels: [PolymarketOrderBookLevel], targetAmount: Double, targetType: TargetType) -> PolymarketMarketFillSimulation {
    if levels.isEmpty {
      return PolymarketMarketFillSimulation(fills: [], hasInsufficientLiquidity: false, remainingAmount: 0, totalNotionalUsd: 0, totalShares: 0, worstPrice: 0)
    }

    var fills: [PolymarketMarketFill] = []
    var remainingAmount = targetAmount
    var totalNotionalUsd = 0.0
    var totalShares = 0.0
    var worstPrice = 0.0

    for i in stride(from: levels.count - 1, through: 0, by: -1) {
      let price = JSMath.number(levels[i].price)
      let availableShares = JSMath.number(levels[i].size)

      let availableTargetAmount = targetType == .notionalUsd ? price * availableShares : availableShares
      let filledTargetAmount = JSMath.min(remainingAmount, availableTargetAmount)
      let shares = targetType == .notionalUsd ? filledTargetAmount / price : filledTargetAmount
      let notionalUsd = shares * price

      fills.append(PolymarketMarketFill(notionalUsd: notionalUsd, price: price, shares: shares))
      totalNotionalUsd += notionalUsd
      totalShares += shares
      remainingAmount -= filledTargetAmount
      worstPrice = price

      if remainingAmount <= executionEpsilon {
        remainingAmount = 0
        break
      }
    }

    return PolymarketMarketFillSimulation(
      fills: fills, hasInsufficientLiquidity: remainingAmount > 0, remainingAmount: remainingAmount,
      totalNotionalUsd: totalNotionalUsd, totalShares: totalShares, worstPrice: worstPrice)
  }

  /// RN `getBestOrderBookPrice`.
  static func bestPrice(_ levels: [PolymarketOrderBookLevel]) -> String {
    levels.last?.price ?? "0"
  }

  /// RN `calculateOrderBookSpread`.
  static func spread(asks: [PolymarketOrderBookLevel], bids: [PolymarketOrderBookLevel]) throws -> String {
    let bestAsk = bestPrice(asks)
    let bestBid = bestPrice(bids)
    if try !SafeMath.greaterThan(bestAsk, "0") || !SafeMath.greaterThan(bestBid, "0") { return "0" }
    return try SafeMath.sub(bestAsk, bestBid)
  }
}

// MARK: - Fees (RN fees.ts, polymarketTradeFee.ts)

enum PolymarketFees {
  static let defaultMinimumOrderSizeUsd = 1.0
  static let pusdDecimals = 6
  private static let platformFeeSettlementDecimals = 5

  /// RN `calculateFillFeesUsd`: aggregate platform fee rounded at Polymarket settlement precision.
  static func calculateFillFeesUsd(feeInfo: PolymarketFeeInfo, fills: [PolymarketMarketFill]) throws -> Double {
    let feeAmountUsd = fills.reduce(0.0) { total, fill in
      total + calculateTakerFeeUsd(feeInfo: feeInfo, price: fill.price, shares: fill.shares)
    }
    return JSMath.number(try SafeMath.toFixed(JSMath.string(feeAmountUsd), platformFeeSettlementDecimals))
  }

  /// RN `calculateTakerFeeUsd`.
  static func calculateTakerFeeUsd(feeInfo: PolymarketFeeInfo, price: Double, shares: Double) -> Double {
    let platformFeePerShare = feeInfo.platformFeeRate * pow(price * (1 - price), feeInfo.platformFeeExponent)
    return shares * platformFeePerShare
  }
}

enum PolymarketTradeFee {
  private static let feeRateCap = "0.03"
  private static let feeTaperMultiplier = "0.14"

  /// RN `calculateTradeFeeUsd`: the Rainbow trade fee for one executed notional at one price (USD string, 6 dp truncated).
  static func calculateTradeFeeUsd(notionalUsd: String, price: String) throws -> String {
    SafeMath.trimTrailingZeros(try SafeMath.truncateToDecimals(try SafeMath.mul(notionalUsd, try calculateFeeRate(price)), PolymarketFees.pusdDecimals))
  }

  /// RN `calculateFeeToCollectUsd` with `PolymarketOrderAmounts` flattened to `tokens`/`usd` strings.
  static func calculateFeeToCollectUsd(tokens: String, usd: String, quotedFeeUsd: String) throws -> String {
    if try !SafeMath.greaterThan(quotedFeeUsd, "0") { return "0" }
    let fee = try calculateMatchedTradeFeeUsd(tokens: tokens, usd: usd)
    return try SafeMath.lessThan(fee, quotedFeeUsd) ? fee : quotedFeeUsd
  }

  private static func calculateFeeRate(_ price: String) throws -> String {
    let taperDistance = try SafeMath.sub("1", price)
    if try !SafeMath.greaterThan(taperDistance, "0") { return "0" }

    let taperRate = try SafeMath.mul(feeTaperMultiplier, taperDistance)
    return try SafeMath.lessThan(taperRate, feeRateCap) ? taperRate : feeRateCap
  }

  private static func calculateMatchedTradeFeeUsd(tokens: String, usd: String) throws -> String {
    if try !SafeMath.greaterThan(tokens, "0") || !SafeMath.greaterThan(usd, "0") { return "0" }
    return try calculateTradeFeeUsd(notionalUsd: usd, price: SafeMath.div(usd, tokens))
  }
}

// MARK: - Market fee info fetching (RN polymarketFeeInfoStore.ts)

/// Fetches and caches `PolymarketFeeInfo` for a market (RN store: staleTime 1 min, cacheTime 10 min, in-flight dedupe).
actor PolymarketFeeInfoStore {
  static let shared = PolymarketFeeInfoStore()

  private static let staleTime: TimeInterval = 60
  private static let cacheTime: TimeInterval = 600

  private var cache: [String: (info: PolymarketFeeInfo, fetchedAt: Date)] = [:]
  private var inFlight: [String: Task<PolymarketFeeInfo, Error>] = [:]

  /// RN `fetchPolymarketFeeInfo`: `.empty` for a missing condition id, otherwise `GET /clob-markets/{conditionId}`.
  func feeInfo(conditionID: String?) async throws -> PolymarketFeeInfo {
    guard let conditionID else { return .empty }
    let now = Date()
    cache = cache.filter { now.timeIntervalSince($0.value.fetchedAt) < Self.cacheTime }
    if let cached = cache[conditionID], now.timeIntervalSince(cached.fetchedAt) < Self.staleTime { return cached.info }
    if let pending = inFlight[conditionID] { return try await pending.value }

    let task = Task { try await Self.fetch(conditionID: conditionID) }
    inFlight[conditionID] = task
    defer { inFlight[conditionID] = nil }
    let info = try await task.value
    cache[conditionID] = (info, Date())
    return info
  }

  /// Uncached fetch (what the RN query-store fetcher does on every refetch).
  static func fetch(conditionID: String) async throws -> PolymarketFeeInfo {
    guard let url = URL(string: "https://clob.polymarket.com/clob-markets/\(conditionID)") else { throw URLError(.badURL) }
    let (data, response) = try await URLSession.shared.data(from: url)
    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else { throw URLError(.badServerResponse) }
    let marketInfo = try JSONDecoder().decode(ClobMarketInfo.self, from: data)

    // SDK `fetchClobMarketInfo`: `!result?.t` throws, and each non-null token reads `result.mts.toString()`.
    guard marketInfo.hasTokens else { throw PolymarketFeeInfoError.missingMarketInfo(conditionID) }
    if marketInfo.hasNonNullToken && !marketInfo.hasMinimumTickSize { throw PolymarketFeeInfoError.missingMarketInfo(conditionID) }

    return PolymarketFeeInfo(
      minimumOrderSize: marketInfo.mos ?? PolymarketFeeInfo.empty.minimumOrderSize,
      platformFeeExponent: marketInfo.feeExponent ?? PolymarketFeeInfo.empty.platformFeeExponent,
      platformFeeRate: marketInfo.feeRate ?? PolymarketFeeInfo.empty.platformFeeRate)
  }
}

enum PolymarketFeeInfoError: Error, LocalizedError {
  case missingMarketInfo(String)
  var errorDescription: String? {
    switch self {
    case .missingMarketInfo(let id): return "failed to fetch market info for condition id \(id)"
    }
  }
}

/// `MarketDetails` fields read by the RN fetcher: `t`, `mts`, `fd.r`, `fd.e`, `mos` (only when a number).
private struct ClobMarketInfo: Decodable {
  private struct AnyValue: Decodable { init(from decoder: Decoder) throws {} }
  private struct FeeDetails: Decodable {
    let r: Double?
    let e: Double?
    private enum CodingKeys: String, CodingKey { case r, e }
    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      r = try? container.decode(Double.self, forKey: .r)
      e = try? container.decode(Double.self, forKey: .e)
    }
  }
  private enum CodingKeys: String, CodingKey { case t, mts, fd, mos }

  let hasTokens: Bool
  let hasNonNullToken: Bool
  let hasMinimumTickSize: Bool
  let mos: Double?
  private let fd: FeeDetails?
  var feeRate: Double? { fd?.r }
  var feeExponent: Double? { fd?.e }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let tokens = try container.decodeIfPresent([AnyValue?].self, forKey: .t)
    hasTokens = tokens != nil
    hasNonNullToken = tokens?.contains(where: { $0 != nil }) ?? false
    hasMinimumTickSize = try container.contains(.mts) && !container.decodeNil(forKey: .mts)
    mos = try? container.decode(Double.self, forKey: .mos)
    fd = try? container.decodeIfPresent(FeeDetails.self, forKey: .fd)
  }
}

// MARK: - JS number semantics

private enum JSMath {
  /// JS `Math.min` (NaN-propagating).
  static func min(_ a: Double, _ b: Double) -> Double {
    if a.isNaN || b.isNaN { return .nan }
    return a < b ? a : (b < a ? b : (a.sign == .minus ? a : b))
  }

  /// JS `Math.max` (NaN-propagating).
  static func max(_ a: Double, _ b: Double) -> Double {
    if a.isNaN || b.isNaN { return .nan }
    return a > b ? a : (b > a ? b : (a.sign == .minus ? b : a))
  }

  /// JS `Number(string)`.
  static func number(_ string: String) -> Double {
    let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return 0 }
    switch trimmed {
    case "Infinity", "+Infinity": return .infinity
    case "-Infinity": return -.infinity
    default: break
    }
    let lower = trimmed.lowercased()
    for (prefix, radix) in [("0x", 16), ("0o", 8), ("0b", 2)] where lower.hasPrefix(prefix) {
      let digits = String(trimmed.dropFirst(2))
      guard !digits.isEmpty, digits.allSatisfy({ $0.isHexDigit }), let value = UInt64(digits, radix: radix) else { return .nan }
      return Double(value)
    }
    let allowed = Set("0123456789.eE+-")
    guard trimmed.allSatisfy({ allowed.contains($0) }) else { return .nan }
    return Double(trimmed) ?? .nan
  }

  /// JS `String(number)` / `Number.prototype.toString()` (shortest round-trip digits, ECMAScript formatting).
  static func string(_ value: Double) -> String {
    if value.isNaN { return "NaN" }
    if value == 0 { return "0" }
    if value.isInfinite { return value < 0 ? "-Infinity" : "Infinity" }

    // Swift's description yields the shortest round-trip digits; re-lay them out the way ECMAScript does.
    let description = abs(value).description
    var mantissa = description
    var exponent = 0
    if let eIndex = description.firstIndex(where: { $0 == "e" || $0 == "E" }) {
      mantissa = String(description[description.startIndex..<eIndex])
      exponent = Int(description[description.index(after: eIndex)...]) ?? 0
    }
    let parts = mantissa.split(separator: ".", omittingEmptySubsequences: false)
    var digits = Array(parts[0] + (parts.count > 1 ? parts[1] : ""))
    var pointPosition = parts[0].count + exponent
    while digits.count > 1, digits.first == "0" {
      digits.removeFirst()
      pointPosition -= 1
    }
    while digits.count > 1, digits.last == "0" { digits.removeLast() }
    let k = digits.count
    let n = pointPosition
    let digitString = String(digits)

    var result: String
    if k <= n && n <= 21 {
      result = digitString + String(repeating: "0", count: n - k)
    } else if 0 < n && n <= 21 {
      result = String(digits[0..<n]) + "." + String(digits[n...])
    } else if -6 < n && n <= 0 {
      result = "0." + String(repeating: "0", count: -n) + digitString
    } else {
      let e = n - 1
      let sign = e < 0 ? "-" : "+"
      let head = k == 1 ? digitString : String(digits[0]) + "." + String(digits[1...])
      result = head + "e" + sign + String(abs(e))
    }
    return value < 0 ? "-" + result : result
  }
}

// MARK: - safeMath.ts port (20-decimal BigInt string math)

private struct SafeMathError: Error {}

private enum SafeMath {
  static let internalPrecision = 20
  static let scaleFactor = BigInt(BigUInt.pow10(internalPrecision))

  // MARK: parsing (isNumberStringWorklet / toStringWorklet / removeDecimalWorklet / scaleUpWorklet)

  /// /^[-+]?\d+(\.\d+)?([eE][-+]?\d+)?$/
  static func isNumberString(_ s: String) -> Bool {
    let b = Array(s.utf8)
    var i = 0
    func digits() -> Bool {
      let start = i
      while i < b.count, b[i] >= 48, b[i] <= 57 { i += 1 }
      return i > start
    }
    if i < b.count, b[i] == 43 || b[i] == 45 { i += 1 }
    guard digits() else { return false }
    if i < b.count, b[i] == 46 {
      i += 1
      guard digits() else { return false }
    }
    if i < b.count, b[i] == 101 || b[i] == 69 {
      i += 1
      if i < b.count, b[i] == 43 || b[i] == 45 { i += 1 }
      guard digits() else { return false }
    }
    return i == b.count
  }

  /// `toStringWorklet` for string input: slices a trailing decimal point not followed by digits.
  static func normalize(_ s: String) -> String {
    let b = Array(s.utf8)
    if b.count >= 2, b.last == 46, b.dropLast().allSatisfy({ $0 >= 48 && $0 <= 57 }) { return String(s.dropLast()) }
    return s
  }

  static func checked(_ s: String) throws -> String {
    let n = normalize(s)
    guard isNumberString(n) else { throw SafeMathError() }
    return n
  }

  /// `parseFloat(value) === 0`.
  static func isZero(_ s: String) -> Bool {
    Double(s) == 0
  }

  static func removeDecimal(_ num: String) throws -> (BigInt, Int) {
    var base = num
    var exp = 0
    var hasExponent = false
    if let eIndex = num.firstIndex(where: { $0 == "e" || $0 == "E" }) {
      hasExponent = true
      base = String(num[num.startIndex..<eIndex])
      guard let parsed = Int(num[num.index(after: eIndex)...]), abs(parsed) <= 100_000 else { throw SafeMathError() }
      exp = parsed
    }
    let parts = base.split(separator: ".", omittingEmptySubsequences: false)
    let baseDecimalPlaces = parts.count == 2 ? parts[1].count : 0
    var joined = parts.joined()
    var negative = false
    if joined.first == "-" { negative = true; joined.removeFirst() } else if joined.first == "+" { joined.removeFirst() }
    var magnitude = try BigUInt(decimalDigits: joined)

    if !hasExponent { return (BigInt(negative: negative, magnitude: magnitude), baseDecimalPlaces) }
    if exp >= 0 {
      magnitude = magnitude * BigUInt.pow10(exp)
      return (BigInt(negative: negative, magnitude: magnitude), baseDecimalPlaces)
    }
    return (BigInt(negative: negative, magnitude: magnitude), baseDecimalPlaces - exp)
  }

  static func scaleUp(_ value: BigInt, _ decimalPlaces: Int) -> BigInt {
    decimalPlaces >= 0
      ? (value * scaleFactor) / BigInt(BigUInt.pow10(decimalPlaces))
      : value * scaleFactor * BigInt(BigUInt.pow10(-decimalPlaces))
  }

  static func scaled(_ s: String) throws -> BigInt {
    let (value, places) = try removeDecimal(s)
    return scaleUp(value, places)
  }

  /// `formatResultWorklet`.
  static func format(_ result: BigInt) -> String {
    let absolute = result.magnitude.decimalString().leftPadded(to: internalPrecision + 1)
    let integerPart = String(absolute.dropLast(internalPrecision))
    let fractionalPart = String(absolute.suffix(internalPrecision)).trimmingTrailingZeros()
    let formatted = fractionalPart.isEmpty ? integerPart : "\(integerPart).\(fractionalPart)"
    return result.isNegative ? "-" + formatted : formatted
  }

  // MARK: arithmetic

  static func sub(_ a: String, _ b: String) throws -> String {
    let x = try checked(a), y = try checked(b)
    if isZero(y) { return x }
    return format(try scaled(x) - scaled(y))
  }

  static func mul(_ a: String, _ b: String) throws -> String {
    let x = try checked(a), y = try checked(b)
    if isZero(x) || isZero(y) { return "0" }
    return format(try (scaled(x) * scaled(y)) / scaleFactor)
  }

  static func div(_ a: String, _ b: String) throws -> String {
    let x = try checked(a), y = try checked(b)
    if isZero(y) { throw SafeMathError() }
    if isZero(x) { return "0" }
    return format(try (scaled(x) * scaleFactor) / scaled(y))
  }

  static func greaterThan(_ a: String, _ b: String) throws -> Bool {
    try scaled(checked(a)) > scaled(checked(b))
  }

  static func lessThan(_ a: String, _ b: String) throws -> Bool {
    try scaled(checked(a)) < scaled(checked(b))
  }

  static func ceil(_ a: String) throws -> String {
    let value = try scaled(checked(a))
    return format(((value + scaleFactor - BigInt(1)) / scaleFactor) * scaleFactor)
  }

  static func floor(_ a: String) throws -> String {
    let value = try scaled(checked(a))
    return format((value / scaleFactor) * scaleFactor)
  }

  /// `toFixedWorklet` (round half away from zero at `decimalPlaces`, clamped to 0...20).
  static func toFixed(_ a: String, _ decimalPlaces: Int) throws -> String {
    let places = Swift.min(Swift.max(decimalPlaces, 0), internalPrecision)
    let value = try scaled(checked(a))

    let roundingScaleFactor = BigUInt.pow10(internalPrecision - places)
    let half = roundingScaleFactor.divMod(BigUInt(2)).quotient
    let absolute = ((value.magnitude + half).divMod(roundingScaleFactor).quotient) * roundingScaleFactor
    let isNegative = value.isNegative && !absolute.isZero

    let padded = absolute.decimalString().leftPadded(to: internalPrecision + 1)
    let integerPart = String(padded.dropLast(internalPrecision))
    // JS `slice(-20, -20 + places)`: empty when places == 20.
    let fractionalPart = places == internalPrecision ? "" : String(padded.suffix(internalPrecision).prefix(places))
    return (isNegative ? "-" : "") + integerPart + (places > 0 ? "." + fractionalPart : "")
  }

  /// `truncateToDecimals`.
  static func truncateToDecimals(_ value: String, _ decimals: Int) throws -> String {
    let multiplier = JSMath.string(pow(10, Double(decimals)))
    let multiplied = try mul(value, multiplier)
    let floored = try floor(multiplied)
    let truncated = try div(floored, multiplier)
    return try toFixed(truncated, decimals)
  }

  /// `trimTrailingZeros`.
  static func trimTrailingZeros(_ value: String) -> String {
    if value.isEmpty || value == "0" { return value }
    let parts = value.split(separator: ".", omittingEmptySubsequences: false)
    if parts.count == 1 { return value }
    let trimmedFractional = parts[1].trimmingTrailingZeros()
    return trimmedFractional.isEmpty ? String(parts[0]) : "\(parts[0]).\(trimmedFractional)"
  }
}

private extension StringProtocol {
  func trimmingTrailingZeros() -> String {
    var s = String(self)
    while s.last == "0" { s.removeLast() }
    return s
  }
}

private extension String {
  func leftPadded(to length: Int) -> String {
    count >= length ? self : String(repeating: "0", count: length - count) + self
  }
}

// MARK: - Minimal arbitrary precision integers (JS BigInt semantics: truncating division)

private struct BigUInt {
  /// Little-endian 32-bit limbs without trailing zero limbs.
  var limbs: [UInt32] = []

  init() {}
  init(_ value: UInt64) {
    var v = value
    while v > 0 {
      limbs.append(UInt32(truncatingIfNeeded: v))
      v >>= 32
    }
  }

  init(decimalDigits: String) throws {
    for scalar in decimalDigits.utf8 {
      guard scalar >= 48, scalar <= 57 else { throw SafeMathError() }
      mulSmall(10)
      addSmall(UInt32(scalar - 48))
    }
  }

  var isZero: Bool { limbs.isEmpty }

  static func pow10(_ exponent: Int) -> BigUInt {
    var result = BigUInt(1)
    var remaining = exponent
    while remaining >= 9 {
      result.mulSmall(1_000_000_000)
      remaining -= 9
    }
    var rest: UInt32 = 1
    for _ in 0..<remaining { rest *= 10 }
    result.mulSmall(rest)
    return result
  }

  private mutating func trim() {
    while limbs.last == 0 { limbs.removeLast() }
  }

  mutating func mulSmall(_ m: UInt32) {
    if limbs.isEmpty { return }
    var carry: UInt64 = 0
    for i in limbs.indices {
      let product = UInt64(limbs[i]) * UInt64(m) + carry
      limbs[i] = UInt32(truncatingIfNeeded: product)
      carry = product >> 32
    }
    if carry > 0 { limbs.append(UInt32(carry)) }
    trim()
  }

  mutating func addSmall(_ a: UInt32) {
    var carry = UInt64(a)
    var i = 0
    while carry > 0 {
      if i == limbs.count { limbs.append(0) }
      let sum = UInt64(limbs[i]) + carry
      limbs[i] = UInt32(truncatingIfNeeded: sum)
      carry = sum >> 32
      i += 1
    }
  }

  func divModSmall(_ d: UInt32) -> (quotient: BigUInt, remainder: UInt32) {
    var result = BigUInt()
    result.limbs = [UInt32](repeating: 0, count: limbs.count)
    var remainder: UInt64 = 0
    for i in stride(from: limbs.count - 1, through: 0, by: -1) {
      let current = (remainder << 32) | UInt64(limbs[i])
      result.limbs[i] = UInt32(current / UInt64(d))
      remainder = current % UInt64(d)
    }
    result.trim()
    return (result, UInt32(remainder))
  }

  static func compare(_ a: BigUInt, _ b: BigUInt) -> Int {
    if a.limbs.count != b.limbs.count { return a.limbs.count < b.limbs.count ? -1 : 1 }
    for i in stride(from: a.limbs.count - 1, through: 0, by: -1) where a.limbs[i] != b.limbs[i] {
      return a.limbs[i] < b.limbs[i] ? -1 : 1
    }
    return 0
  }

  static func + (a: BigUInt, b: BigUInt) -> BigUInt {
    var result = BigUInt()
    var carry: UInt64 = 0
    for i in 0..<Swift.max(a.limbs.count, b.limbs.count) {
      let sum = UInt64(i < a.limbs.count ? a.limbs[i] : 0) + UInt64(i < b.limbs.count ? b.limbs[i] : 0) + carry
      result.limbs.append(UInt32(truncatingIfNeeded: sum))
      carry = sum >> 32
    }
    if carry > 0 { result.limbs.append(UInt32(carry)) }
    return result
  }

  /// Requires `a >= b`.
  static func - (a: BigUInt, b: BigUInt) -> BigUInt {
    var result = BigUInt()
    var borrow: Int64 = 0
    for i in 0..<a.limbs.count {
      var difference = Int64(a.limbs[i]) - Int64(i < b.limbs.count ? b.limbs[i] : 0) - borrow
      if difference < 0 {
        difference += 1 << 32
        borrow = 1
      } else {
        borrow = 0
      }
      result.limbs.append(UInt32(difference))
    }
    result.trim()
    return result
  }

  static func * (a: BigUInt, b: BigUInt) -> BigUInt {
    if a.isZero || b.isZero { return BigUInt() }
    var result = BigUInt()
    result.limbs = [UInt32](repeating: 0, count: a.limbs.count + b.limbs.count)
    for i in 0..<a.limbs.count {
      var carry: UInt64 = 0
      for j in 0..<b.limbs.count {
        let current = UInt64(result.limbs[i + j]) + UInt64(a.limbs[i]) * UInt64(b.limbs[j]) + carry
        result.limbs[i + j] = UInt32(truncatingIfNeeded: current)
        carry = current >> 32
      }
      result.limbs[i + b.limbs.count] = UInt32(carry)
    }
    result.trim()
    return result
  }

  private mutating func shiftLeftOne() {
    var carry: UInt32 = 0
    for i in limbs.indices {
      let next = limbs[i] >> 31
      limbs[i] = (limbs[i] << 1) | carry
      carry = next
    }
    if carry > 0 { limbs.append(carry) }
  }

  func divMod(_ divisor: BigUInt) -> (quotient: BigUInt, remainder: BigUInt) {
    precondition(!divisor.isZero, "division by zero")
    if BigUInt.compare(self, divisor) < 0 { return (BigUInt(), self) }
    if divisor.limbs.count == 1 {
      let (q, r) = divModSmall(divisor.limbs[0])
      return (q, BigUInt(UInt64(r)))
    }
    var quotient = BigUInt()
    quotient.limbs = [UInt32](repeating: 0, count: limbs.count)
    var remainder = BigUInt()
    for bit in stride(from: limbs.count * 32 - 1, through: 0, by: -1) {
      remainder.shiftLeftOne()
      if (limbs[bit / 32] >> UInt32(bit % 32)) & 1 == 1 {
        if remainder.limbs.isEmpty { remainder.limbs = [1] } else { remainder.limbs[0] |= 1 }
      }
      if BigUInt.compare(remainder, divisor) >= 0 {
        remainder = remainder - divisor
        quotient.limbs[bit / 32] |= 1 << UInt32(bit % 32)
      }
    }
    quotient.trim()
    return (quotient, remainder)
  }

  func decimalString() -> String {
    if isZero { return "0" }
    var chunks: [String] = []
    var current = self
    while !current.isZero {
      let (q, r) = current.divModSmall(1_000_000_000)
      chunks.append(String(r))
      current = q
    }
    var result = chunks.removeLast()
    for chunk in chunks.reversed() { result += String(repeating: "0", count: 9 - chunk.count) + chunk }
    return result
  }
}

private struct BigInt: Comparable {
  private(set) var isNegative: Bool
  private(set) var magnitude: BigUInt

  init(negative: Bool, magnitude: BigUInt) {
    self.magnitude = magnitude
    isNegative = negative && !magnitude.isZero
  }

  init(_ magnitude: BigUInt) { self.init(negative: false, magnitude: magnitude) }
  init(_ value: UInt64) { self.init(negative: false, magnitude: BigUInt(value)) }

  static func + (a: BigInt, b: BigInt) -> BigInt {
    if a.isNegative == b.isNegative { return BigInt(negative: a.isNegative, magnitude: a.magnitude + b.magnitude) }
    if BigUInt.compare(a.magnitude, b.magnitude) >= 0 { return BigInt(negative: a.isNegative, magnitude: a.magnitude - b.magnitude) }
    return BigInt(negative: b.isNegative, magnitude: b.magnitude - a.magnitude)
  }

  static prefix func - (a: BigInt) -> BigInt { BigInt(negative: !a.isNegative, magnitude: a.magnitude) }
  static func - (a: BigInt, b: BigInt) -> BigInt { a + (-b) }

  static func * (a: BigInt, b: BigInt) -> BigInt {
    BigInt(negative: a.isNegative != b.isNegative, magnitude: a.magnitude * b.magnitude)
  }

  /// Truncating division (rounds toward zero), like JS BigInt.
  static func / (a: BigInt, b: BigInt) -> BigInt {
    BigInt(negative: a.isNegative != b.isNegative, magnitude: a.magnitude.divMod(b.magnitude).quotient)
  }

  static func == (a: BigInt, b: BigInt) -> Bool { a.isNegative == b.isNegative && BigUInt.compare(a.magnitude, b.magnitude) == 0 }

  static func < (a: BigInt, b: BigInt) -> Bool {
    if a.isNegative != b.isNegative { return a.isNegative }
    let c = BigUInt.compare(a.magnitude, b.magnitude)
    return a.isNegative ? c > 0 : c < 0
  }
}
