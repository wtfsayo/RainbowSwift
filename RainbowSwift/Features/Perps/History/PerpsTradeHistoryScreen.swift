// Port of src/features/perps/screens/perps-trade-history/PerpsTradeHistoryScreen.tsx
// + components/TradeListItem.tsx + stores/hlTradesStore.ts (createTradeHistory / execution type)
// Screen: background PERPS_BACKGROUND, sheet handle, Navbar 60 at top inset + 16
// ├─ title "Hyperliquid Activity" 20pt heavy over "N TRADES" 11pt heavy labelQuaternary, gap 12
// ├─ separatorTertiary 4/3, margin top 8, horizontal 24
// └─ list: horizontal 24, bottom 32, estimated row 68; separators between rows;
//    loading spinner / empty state (124, gap 20, bottom 24) inside vertical padding 40
// Row (TradeListItem): gap 10, optional market icon 36, vertical 16, inner gap 12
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
    order.isPositionTpsl && (order.orderType.contains("Take Profit") || order.orderType.contains("Stop"))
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
    } else if order.isPositionTpsl && order.orderType.contains("Take Profit") {
      executionType = .takeProfitExecuted
    } else if order.isPositionTpsl && order.orderType.contains("Stop") {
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

// MARK: - Screen

struct PerpsTradeHistoryScreen: View {
  @Environment(PerpsStore.self) private var store
  @Environment(AppModel.self) private var app
  @State private var selectedTrade: PerpsTrade?
  @State private var isInitialLoad = true
  @State private var error: String?

  var body: some View {
    let trades = perpsTrades(store)
    VStack(spacing: 0) {
      VStack(spacing: 12) {
        RText("\(L.t("perps.common.title")) \(L.t("perps.activity.title"))", RainbowType(size: 20, lineHeight: 24, tracking: 0.36, weight: .heavy), weight: .heavy, token: .label, align: .center)
        RText(L.t("perps.activity.trades_count", ["count": trades.count]), .mini11, weight: .heavy, token: .labelQuaternary, align: .center)
      }
      .frame(maxWidth: .infinity).frame(height: 60)
      .padding(.top, 16)
      PerpsSeparator().padding(.top, 8).padding(.horizontal, 24)
      if isInitialLoad && trades.isEmpty {
        ProgressView().controlSize(.large).tint(RColor.label)
          .frame(maxWidth: .infinity).padding(.vertical, 40)
      } else if trades.isEmpty {
        if let error {
          RText(error, .body17, color: RColor.negative, align: .center).padding(.horizontal, 24).padding(.vertical, 40)
        } else {
          emptyState
        }
        Spacer(minLength: 0)
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(Array(trades.enumerated()), id: \.element.id) { index, trade in
              if index > 0 { PerpsSeparator() }
              Button { selectedTrade = trade } label: {
                PerpsTradeRow(trade: trade, market: store.markets.first { $0.symbol == trade.fill.coin }, showIcon: true)
              }.buttonStyle(.pressAnimation(scaleTo: 0.94))
            }
          }.padding(.horizontal, 24).padding(.bottom, 32)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(perpsBackground.ignoresSafeArea())
    .presentationDragIndicator(.visible)
    .sheet(item: $selectedTrade) { trade in PerpsTradeDetailsSheet(trade: trade) }
    .task(id: app.account?.address) {
      guard let address = app.account?.address else { isInitialLoad = false; return }
      do { try await store.refreshHistory(address: address); error = nil } catch { self.error = error.localizedDescription }
      isInitialLoad = false
    }
  }

  /// ListEmptyComponent (PerpsTradeHistoryScreen.tsx:68-77); the infinity glyph is assets/infinity.png tinted HYPERLIQUID_COLORS.green.
  private var emptyState: some View {
    VStack(spacing: 20) {
      Image(systemName: "infinity").font(.system(size: 28, weight: .heavy)).foregroundStyle(Color(hex: 0x3ECFAD))
      RText(L.t("perps.activity.no_previous_trades"), RainbowType(size: 20, lineHeight: 24, tracking: 0.36, weight: .heavy), weight: .heavy, token: .labelSecondary, align: .center)
    }
    .frame(height: 124).padding(.bottom, 24).padding(.vertical, 40)
  }
}

// MARK: - Row (TradeListItem.tsx)

struct PerpsTradeRow: View {
  let trade: PerpsTrade
  let market: PerpsMarket?
  let showIcon: Bool

  private var fill: PerpsFill { trade.fill }
  private var pnlValue: Decimal { perpsDecimal(fill.closedPnl) }
  private var descriptionToken: RForeground { trade.executionType.isLiquidation ? .red : .labelTertiary }

  /// TradeListItem.tsx:41-49
  private var leftHandSide: String {
    if trade.isTriggerOrder {
      let size = perpsDecimal(fill.sz)
      guard size != 0 else { return "0%" }
      let percent = AmountFormatting.round(abs(perpsDecimal(fill.startPosition) / size * 100), places: 0)
      return "\(AmountFormatting.plainString(percent))%"
    }
    return perpsFormatUSD(perpsDecimal(fill.sz) * perpsDecimal(fill.px))
  }

  /// TradeListItem.tsx:51-53
  private var pnlText: String { "\(pnlValue >= 0 ? "+" : "") \(perpsFormatUSD(trade.netPnl))" }

  var body: some View {
    HStack(spacing: 10) {
      if showIcon { perpsMarketIcon(market, symbol: fill.coin, size: 36) }
      VStack(spacing: 12) {
        HStack {
          HStack(spacing: 2) {
            RText(trade.executionType.icon, RainbowType(size: 11, lineHeight: 14, tracking: 0, weight: .semibold), weight: .semibold, token: descriptionToken, align: .center)
              .frame(width: 18, height: 8)
            RText(trade.executionType.description, .caption13Semibold, weight: .semibold, token: descriptionToken)
          }
          Spacer(minLength: 0)
          RText(perpsTradeRowDate(fill.time), .caption13, weight: .medium, token: .labelQuaternary, align: .trailing)
        }
        HStack {
          HStack(spacing: 0) {
            RText(leftHandSide, .body17Semibold, weight: .semibold, token: .label)
            RText("\u{2005}@\u{2005}", .body17Semibold, weight: .semibold, token: .labelQuaternary)
            RText(perpsAssetPrice(fill.px), .body17Semibold, weight: .semibold, token: .label)
          }
          Spacer(minLength: 0)
          if pnlValue != 0 {
            RText(pnlText, .body17Semibold, weight: .semibold, token: pnlValue >= 0 ? .green : .red, align: .trailing)
          }
        }
      }.padding(.vertical, 16)
    }.contentShape(Rectangle())
  }
}

// MARK: - Formatting

/// Separator color separatorTertiary, thickness THICK_BORDER_WIDTH (styles/constants.ts:1).
struct PerpsSeparator: View {
  var body: some View { Rectangle().fill(RColor.separatorTertiary).frame(height: 4.0 / 3.0) }
}

func perpsDecimal(_ value: String) -> Decimal { Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")) ?? 0 }

/// HyperliquidTokenIcon (TradeListItem.tsx:66): market icon, falling back to the symbol glyph.
func perpsMarketIcon(_ market: PerpsMarket?, symbol: String, size: CGFloat) -> some View {
  RainbowCoinIcon(icon: market?.metadata?.iconUrl.flatMap(URL.init(string:)), symbol: market?.symbol ?? symbol, size: size)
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

/// TradeListItem.tsx:38 date-fns format 'MMM d, h:mm aaa' (lowercase am/pm).
func perpsTradeRowDate(_ time: Int64) -> String {
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.dateFormat = "MMM d, h:mm"
  let meridiem = Calendar.current.component(.hour, from: Date(timeIntervalSince1970: Double(time) / 1000)) < 12 ? "am" : "pm"
  return "\(formatter.string(from: Date(timeIntervalSince1970: Double(time) / 1000))) \(meridiem)"
}
