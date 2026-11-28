// Port of src/features/perps/screens/perps-trade-history/PerpsTradeHistoryScreen.tsx
// + components/TradeListItem.tsx + stores/hlTradesStore.ts (createTradeHistory / execution type)
// Screen: background PERPS_BACKGROUND, sheet handle, Navbar 60 at top inset + 16
// ├─ title "Hyperliquid Activity" 20pt heavy over "N TRADES" 11pt heavy labelQuaternary, gap 12
// ├─ separatorTertiary 4/3, margin top 8, horizontal 24
// └─ list: horizontal 24, bottom 32, estimated row 68; separators between rows;
//    loading spinner / empty state (124, gap 20, bottom 24) inside vertical padding 40
// Row (TradeListItem): gap 10, optional market icon 36, vertical 16, inner gap 12
import SwiftUI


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
      Image("infinity").renderingMode(.template).foregroundStyle(RColor.Perps.tradeInfo)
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

