// Port of src/features/perps/stores/hlTradesStore.ts
import SwiftUI
// MARK: - HlTrade (types.ts:99-135, hlTradesStore.ts:89-194)

struct PerpsTrade: Identifiable {
  /// types.ts:99-108 TradeExecutionType
  enum ExecutionType {
    case takeProfitExecuted, stopLossExecuted, longOpened, shortOpened, longClosed, shortClosed, longLiquidated, shortLiquidated

    /// hlTradesStore.ts:23-32 tradeExecutionDescriptions
    var description: String {
      switch self {
      case .takeProfitExecuted: L.t("perps.history.trade_execution.take_profit_executed")
      case .stopLossExecuted: L.t("perps.history.trade_execution.stop_loss_executed")
      case .longOpened: L.t("perps.history.trade_execution.long_opened")
      case .shortOpened: L.t("perps.history.trade_execution.short_opened")
      case .longClosed: L.t("perps.history.trade_execution.long_closed")
      case .shortClosed: L.t("perps.history.trade_execution.short_closed")
      case .longLiquidated: L.t("perps.history.trade_execution.long_liquidated")
      case .shortLiquidated: L.t("perps.history.trade_execution.short_liquidated")
      }
    }

    /// TradeListItem.tsx:16-25 descriptionIcons
    var icon: String {
      switch self {
      case .longLiquidated, .shortLiquidated: "\u{10005E}"
      case .longOpened, .shortOpened: "\u{10004C}"
      case .longClosed, .shortClosed: "\u{10004E}"
      case .takeProfitExecuted: "\u{100441}"
      case .stopLossExecuted: "\u{101633}"
      }
    }

    /// TradeListItem.tsx:59-61
    var isLiquidation: Bool { self == .longLiquidated || self == .shortLiquidated }
  }

  let fill: PerpsFill
  let order: PerpsHistoricalOrder.Order
  let executionType: ExecutionType

  var id: Int64 { fill.tid }
  /// hlTradesStore.ts:90-92 triggerOrderType != undefined
  var isTriggerOrder: Bool {
    order.isPositionTpsl && PerpsRules.triggerKind(order.orderType) != nil
  }
  /// hlTradesStore.ts:118 netPnl = closedPnl - fee
  var netPnl: Decimal { perpsDecimal(fill.closedPnl) - perpsDecimal(fill.fee) }

  /// convertFillAndOrderToTrade + getTradeExecutionType (hlTradesStore.ts:89-130,171-194)
  init(fill: PerpsFill, order: PerpsHistoricalOrder.Order) {
    self.fill = fill
    self.order = order
    let startPosition = Double(fill.startPosition) ?? 0
    let isBuy = order.side == "B"
    let isLong = isBuy ? startPosition >= 0 : startPosition > 0
    if fill.liquidation != nil {
      executionType = isLong ? .longLiquidated : .shortLiquidated
    } else if order.isPositionTpsl && PerpsRules.triggerKind(order.orderType) == .takeProfit {
      executionType = .takeProfitExecuted
    } else if order.isPositionTpsl && PerpsRules.triggerKind(order.orderType) == .stopLoss {
      executionType = .stopLossExecuted
    } else if (isBuy && startPosition >= 0) || (!isBuy && startPosition <= 0) {
      executionType = isBuy ? .longOpened : .shortOpened
    } else {
      executionType = isBuy ? .shortClosed : .longClosed
    }
  }
}

/// hlTradesStore.ts:132-149 createTradeHistory: fills joined to their historical order by oid
/// (fills without a matching order are dropped; later duplicate orders win).
@MainActor func perpsTrades(_ store: PerpsStore) -> [PerpsTrade] {
  var orders: [Int64: PerpsHistoricalOrder.Order] = [:]
  for entry in store.historicalOrders { orders[entry.order.oid] = entry.order }
  return store.fills.compactMap { fill in orders[fill.oid].map { PerpsTrade(fill: fill, order: $0) } }
}
// MARK: - Formatting

/// Separator color separatorTertiary, thickness THICK_BORDER_WIDTH (styles/constants.ts:1).
struct PerpsSeparator: View {
  var body: some View { Rectangle().fill(RColor.separatorTertiary).frame(height: 4.0 / 3.0) }
}

func perpsDecimal(_ value: String) -> Decimal { Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")) ?? 0 }

/// HyperliquidTokenIcon (TradeListItem.tsx:66): market icon, falling back to the symbol glyph.
func perpsMarketIcon(_ market: PerpsMarket?, symbol: String, size: CGFloat) -> some View {
  PerpsTokenIcon(market: market, symbol: symbol, size: size)
}

/// features/currency/utils/formatUsd.ts: USD-only, 2 decimals, grouped, "-" before "$".
func perpsFormatUSD(_ value: Decimal) -> String {
  let formatted = AmountFormatting.grouped(AmountFormatting.round(abs(value), places: 2), fractionDigits: 2)
  return "\(value < 0 ? "-" : "")$\(formatted)"
}

/// utils/formatPerpAssetPrice.ts + formatOrderPrice.ts (perp, sizeDecimals 0): integers keep 0 decimals, otherwise
/// 5 significant figures capped at MAX_DECIMALS_PERP (6), shown with at least 2 decimals.
func perpsAssetPrice(_ value: String) -> String {
  let price = perpsDecimal(value)
  let magnitudeValue = abs(price)
  if AmountFormatting.round(magnitudeValue, places: 0) == magnitudeValue {
    return "\(price < 0 ? "-" : "")$\(AmountFormatting.grouped(magnitudeValue, fractionDigits: 0))"
  }
  let maxSignificantFigures = 5, maxDecimalsPerp = 6
  let exponent = Int(floor(log10(NSDecimalNumber(decimal: magnitudeValue).doubleValue)))
  let decimalsForSignificantFigures: Int
  if exponent >= 0 {
    decimalsForSignificantFigures = exponent + 1 >= maxSignificantFigures ? 0 : maxSignificantFigures - (exponent + 1)
  } else {
    // significantDecimalsWorklet: 1-based position of the first non-zero fractional digit
    decimalsForSignificantFigures = -exponent + maxSignificantFigures - 1
  }
  let decimals = min(maxDecimalsPerp, max(0, decimalsForSignificantFigures))
  let rounded = AmountFormatting.round(magnitudeValue, places: decimals)
  let fractionDigits = decimals > 0 ? max(2, decimals) : 0
  let isNegative = price < 0 && rounded != 0
  return "\(isNegative ? "-" : "")$\(AmountFormatting.grouped(rounded, fractionDigits: fractionDigits))"
}

private let perpsTradeDateFormatter: DateFormatter = {
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.dateFormat = "MMM d, h:mm"
  return formatter
}()

/// TradeListItem.tsx:38 date-fns format 'MMM d, h:mm aaa' (lowercase am/pm).
func perpsTradeRowDate(_ time: Int64) -> String {
  let date = Date(timeIntervalSince1970: Double(time) / 1000)
  let meridiem = Calendar.current.component(.hour, from: date) < 12 ? "am" : "pm"
  return "\(perpsTradeDateFormatter.string(from: date)) \(meridiem)"
}
