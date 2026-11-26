// Port of src/features/perps/screens/perp-detail-screen/PerpDetailScreen.tsx
// SlackSheet: dark #15171A, horizontal 24, top 96, gap 28, footer 92 + safe area
// ├─ name: icon 44, gap 20; name 22 and Perp pill height 24 radius 10
// ├─ Chart: full bleed 24, timeframe selector
// ├─ position and trigger orders (when present)
// ├─ separator, About (expanded): stat rows height 36, gap 4, radius 14
// └─ separator, History (expanded): rows 68, first 10 and More
// Trade history: horizontal 24, separator 4/3, rows 68, bottom 32
// About sheet: horizontal 24, vertical 36, gap 20, icon 44
// Explain sheet: 3 steps, panel height 675, title 44, subtitle 17
import SwiftUI

private let perpsBackground = Color(uiColor: UIColor { traits in
  traits.userInterfaceStyle == .dark
    ? UIColor(rnRed: 21, green: 23, blue: 26)
    : UIColor(rnRed: 250, green: 250, blue: 250)
})
/// context/PerpsAccentColorContext.tsx:8-9,18: HYPERLIQUID_GREEN (#3ECFAD) dark, HYPERLIQUID_GREEN_LIGHT (#31C8A4) light.
let perpsGreen = Color(uiColor: UIColor { traits in
  UIColor(rnHex: traits.userInterfaceStyle == .dark ? 0x3ECFAD : 0x31C8A4)
})
/// PerpDetailScreen.tsx:35 NeutralPill: ETH_COLOR_DARK (#677483) @ 0.16 dark, #09111F @ 0.04 light.
private let perpsNeutralPill = Color(uiColor: UIColor { traits in
  traits.userInterfaceStyle == .dark ? UIColor(rnHex: 0x677483, alpha: 0.16) : UIColor(rnHex: 0x09111F, alpha: 0.04)
})

struct PerpsDetailScreen: View {
  @Environment(\.colorScheme) private var colorScheme
  let symbol: String
  @Environment(PerpsStore.self) private var store
  @Environment(AppModel.self) private var app
  @State private var aboutExpanded = true
  @State private var historyExpanded = true
  @State private var showAll = false
  @State private var selectedFill: PerpsFill?
  @State private var showNewPosition = false
  @State private var historyError: String?

  private var market: PerpsMarket? { store.markets.first { $0.symbol == symbol } }
  private var position: PerpsClearinghouse.PositionEntry.Position? {
    store.accounts.values.flatMap(\.assetPositions).map(\.position).first { $0.coin == symbol }
  }
  private var trades: [PerpsFill] { matchedTrades(store).filter { $0.coin == symbol } }

  var body: some View {
    ZStack(alignment: .bottom) {
      perpsBackground.ignoresSafeArea()
      if let market {
        ScrollView {
          VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 20) {
              marketIcon(market, size: 44)
              HStack(spacing: 8) {
                RText(market.metadata?.name ?? symbol, .heading22, weight: .heavy, token: .labelSecondary)
                pill(L.t("perps.about.perp"))
                if let position { pill("\(position.leverage.value)x"); pill(L.t((Double(position.szi) ?? 0) >= 0 ? "perps.position_side.long" : "perps.position_side.short")) }
              }
            }
            PerpsPriceChart(symbol: symbol, price: market.price)
              .padding(.horizontal, -24)
            if let position {
              VStack(alignment: .leading, spacing: 12) {
                RText(L.t("perps.actions.open_position"), .title20, weight: .heavy)
                stat(L.t("perps.positions.position_value"), usd(position.positionValue), highlighted: true)
                if let entry = position.entryPx { stat(L.t("perps.positions.entry_price"), usd(entry)) }
                stat(L.t("perps.positions.mark_price_full"), usd(market.price), highlighted: true)
                if let liquidation = position.liquidationPx { stat(L.t("perps.positions.liquidation_price"), usd(liquidation)) }
                stat(L.t("perps.positions.funding"), usd(position.cumFunding.sinceOpen), highlighted: true)
              }
              separator
              VStack(alignment: .leading, spacing: 12) {
                RText(L.t("perps.trigger_orders.title"), .title20, weight: .heavy)
                ForEach(store.openOrders.filter { $0.coin == symbol }) { order in
                  stat(order.orderType, usd(order.triggerPx), highlighted: true)
                }
              }
            }
            separator
            sectionHeader(L.t("perps.about.title"), expanded: $aboutExpanded)
            if aboutExpanded {
              VStack(spacing: 4) {
                stat(L.t("perps.about.asset_type"), L.t("perps.about.perp"), highlighted: true)
                stat(L.t("perps.about.platform"), "Hyperliquid")
                stat(L.t("perps.about.market_deployer"), market.dex.isEmpty ? "Hyperliquid" : market.dex, highlighted: true)
                stat(L.t("perps.about.volume_24h"), usd(market.context.dayNtlVlm))
                stat(L.t("perps.about.open_interest"), usdProduct(market.context.openInterest, market.price), highlighted: true)
                stat(L.t("perps.about.funding"), percent(market.context.funding))
              }
            }
            separator
            sectionHeader(L.t("perps.history.title"), expanded: $historyExpanded)
            if historyExpanded {
              if let historyError { RText(historyError, .caption13, color: RColor.negative) }
              else if trades.isEmpty { RText(L.t("perps.history.no_trades"), .body17, weight: .heavy, token: .labelQuaternary).frame(maxWidth: .infinity).padding(.vertical, 28) }
              else {
                VStack(spacing: 0) {
                  ForEach(Array((showAll ? trades : Array(trades.prefix(10))).enumerated()), id: \.element.id) { index, fill in
                    if index > 0 { separator }
                    Button { selectedFill = fill } label: { PerpsTradeRow(fill: fill, order: order(for: fill), market: market, showIcon: false) }
                      .buttonStyle(.pressAnimation(scaleTo: 0.94))
                  }
                  if trades.count > 10 && !showAll {
                    Button { showAll = true } label: { RText(L.t("perps.common.more"), .body17, weight: .bold, color: perpsGreen).frame(maxWidth: .infinity).padding(12).background(perpsGreen.opacity(0.03), in: RoundedRectangle(cornerRadius: 18)) }
                      .buttonStyle(.pressAnimation(scaleTo: 0.98)).padding(.top, 12)
                  }
                }
              }
            }
          }
          .padding(.horizontal, 24).padding(.top, 96).padding(.bottom, 112)
        }
        Button { showNewPosition = true } label: {
          RText(L.t(position == nil ? "perps.actions.open_position" : "perps.add_to_position.title"), .title20, weight: .black, color: colorScheme == .dark ? .black : .white)
            .frame(maxWidth: .infinity).frame(height: 48).background(perpsGreen, in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.pressAnimation(scaleTo: 0.96)).padding(.horizontal, 24).padding(.bottom, 12).background(perpsBackground)
      } else if store.isLoading { ProgressView().tint(RColor.label) }
      else { RText(store.error ?? "Market unavailable", .body17, token: .labelSecondary) }
    }
    .sheet(item: $selectedFill) { fill in PerpsTradeDetailsSheet(fill: fill, order: order(for: fill)) }
    .sheet(isPresented: $showNewPosition) { PerpsNewPositionScreen(symbol: symbol) }
    .task(id: app.account?.address) {
      guard let address = app.account?.address else { return }
      if store.markets.isEmpty { await store.refresh(address: address) }
      do { try await store.refreshHistory(address: address); try await store.refreshOrders(address: address); historyError = nil }
      catch { historyError = error.localizedDescription }
    }
  }
  private func order(for fill: PerpsFill) -> PerpsHistoricalOrder.Order? { store.historicalOrders.first { $0.order.oid == fill.oid }?.order }
}

private struct PerpsPriceChart: View {
  @Environment(\.colorScheme) private var colorScheme
  let symbol: String
  let price: String
  @Environment(PerpsStore.self) private var store
  @State private var range = ChartRange.hour
  @State private var candles: [PerpsCandle] = []
  @State private var loading = true
  @State private var displayedPrice: Double?
  @State private var displayedChange: Double?
  @State private var inspecting = false
  @State private var error: String?
  enum ChartRange: String, CaseIterable {
    case minute = "1M", fiveMinutes = "5M", fifteenMinutes = "15M", hour = "1H"
    case fourHours = "4H", twelveHours = "12H", day = "1D", week = "1W"
    var seconds: Int64 {
      switch self {
      case .minute: 60; case .fiveMinutes: 300; case .fifteenMinutes: 900; case .hour: 3600
      case .fourHours: 14400; case .twelveHours: 43200; case .day: 86400; case .week: 604800
      }
    }
    var interval: String {
      switch self {
      case .minute: "1m"; case .fiveMinutes: "5m"; case .fifteenMinutes: "15m"; case .hour: "1h"
      case .fourHours: "4h"; case .twelveHours: "12h"; case .day: "1d"; case .week: "1w"
      }
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 20) {
        RText(displayedPrice.map { AmountFormatting.nativeDisplay(Decimal($0)) } ?? usd(price), .heading34, weight: .heavy)
        if let change = displayedChange {
          RText(String(format: "%+.2f%%  %@", change, range.rawValue), .title20, weight: .heavy,
                color: change >= 0 ? RColor.Legacy.green : RColor.Legacy.red)
        }
      }.padding(.horizontal, 24)
      Group {
        if loading { ProgressView().tint(RColor.label).frame(maxWidth: .infinity, maxHeight: .infinity) }
        else if let error { RText(error, .caption13, token: .labelTertiary).frame(maxWidth: .infinity, maxHeight: .infinity) }
        else if candles.isEmpty { RText(L.t("expanded_state.chart.no_chart_data"), .caption13, token: .labelTertiary).frame(maxWidth: .infinity, maxHeight: .infinity) }
        else {
          CandlestickChart(
            candles: candles.compactMap { candle in
              guard let open = Double(candle.o), let high = Double(candle.h),
                    let low = Double(candle.l), let close = Double(candle.c),
                    let volume = Double(candle.v),
                    [open, high, low, close, volume].allSatisfy(\.isFinite) else { return nil }
              return ChartCandle(date: Date(timeIntervalSince1970: Double(candle.t) / 1000),
                                 open: open, high: high, low: low, close: close, volume: volume)
            },
            symbol: symbol, accent: colorScheme == .dark ? Color(hex: 0x677483) : RColor.labelSecondary, background: perpsBackground,
            displayedPrice: $displayedPrice, displayedChange: $displayedChange, isInspecting: $inspecting,
            currency: .usd
          )
        }
      }
      ScrollView(.horizontal, showsIndicators: false) {
        HStack { ForEach(ChartRange.allCases, id: \.self) { item in
          Button { range = item } label: { RText(item.rawValue, .caption13, weight: .heavy, resolvedColor: { [self] mode, contextAccent in range == item ? perpsGreen : RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) }).frame(minWidth: 44, minHeight: 44) }.buttonStyle(.plain)
        }}
      }.padding(.horizontal, 16)
    }.task(id: "\(symbol):\(range.rawValue)") {
      loading = true; error = nil
      let end = Int64(Date().timeIntervalSince1970 * 1000)
      do { let result = try await store.candles(symbol: symbol, interval: range.interval, startTime: end - range.seconds * 200 * 1000, endTime: end); if !Task.isCancelled { candles = result.sorted { $0.t < $1.t } } }
      catch { if !Task.isCancelled { self.error = error.localizedDescription } }
      if !Task.isCancelled { loading = false }
    }
  }
}

struct PerpsTradeHistoryScreen: View {
  @Environment(PerpsStore.self) private var store
  @Environment(AppModel.self) private var app
  @State private var selectedFill: PerpsFill?
  @State private var loading = true
  @State private var error: String?
  var body: some View {
    ZStack { perpsBackground.ignoresSafeArea()
      VStack(spacing: 12) {
        RText(L.t("perps.common.title") + " " + L.t("perps.activity.title"), .title20, weight: .heavy)
        RText(L.t("perps.activity.trades_count", ["count": matchedTrades(store).count]), .mini11, weight: .heavy, token: .labelQuaternary)
        separator.padding(.top, 8)
        if loading { ProgressView().tint(RColor.label).padding(.vertical, 40) }
        else if let error { RText(error, .body17, color: RColor.negative).padding(.vertical, 40) }
        else if matchedTrades(store).isEmpty { RText(L.t("perps.activity.no_previous_trades"), .title20, weight: .heavy, token: .labelSecondary).padding(.vertical, 60) }
        else { ScrollView { LazyVStack(spacing: 0) {
          ForEach(matchedTrades(store)) { fill in
            Button { selectedFill = fill } label: { PerpsTradeRow(fill: fill, order: order(for: fill), market: store.markets.first { $0.symbol == fill.coin }, showIcon: true) }.buttonStyle(.pressAnimation(scaleTo: 0.94))
            separator
          }
        }.padding(.bottom, 32) } }
        Spacer(minLength: 0)
      }.padding(.horizontal, 24).padding(.top, 32)
    }.sheet(item: $selectedFill) { fill in PerpsTradeDetailsSheet(fill: fill, order: order(for: fill)) }
      .task(id: app.account?.address) {
        guard let address = app.account?.address else { loading = false; return }
        loading = true
        do { try await store.refreshHistory(address: address); error = nil } catch { self.error = error.localizedDescription }
        loading = false
      }
  }
  private func order(for fill: PerpsFill) -> PerpsHistoricalOrder.Order? { store.historicalOrders.first { $0.order.oid == fill.oid }?.order }
}

struct PerpsTradeDetailsSheet: View {
  let fill: PerpsFill
  let order: PerpsHistoricalOrder.Order?
  @State private var hidden = false
  private var net: Decimal { decimal(fill.closedPnl) - decimal(fill.fee) }
  private var opening: Bool { fill.dir.contains("Open") }
  private var entry: Decimal? {
    let pnl = decimal(fill.closedPnl), size = decimal(fill.sz)
    guard pnl != 0, size != 0 else { return nil }
    return decimal(fill.px) - pnl / (fill.side == "B" ? -size : size)
  }
  var body: some View {
    ZStack { perpsBackground.ignoresSafeArea()
      VStack(spacing: 20) {
        RText(tradeDescription(fill, order), .heading26, weight: .heavy)
        if !opening { RText(AmountFormatting.nativeDisplay(net), .heading44, weight: .heavy, color: net < 0 ? RColor.negative : RColor.positive) }
        VStack(spacing: 4) {
          stat(L.t("perps.trade_details_sheet.market"), fill.coin, highlighted: true)
          if opening { stat(L.t("perps.trade_details_sheet.entry_price"), usd(fill.px)) }
          else {
            if let entry { stat(L.t("perps.trade_details_sheet.entry_price"), AmountFormatting.nativeDisplay(entry)) }
            stat(L.t("perps.trade_details_sheet.close_price"), usd(fill.px), highlighted: true)
            Button { hidden.toggle() } label: { stat(L.t(net < 0 ? "perps.trade_details_sheet.loss" : "perps.trade_details_sheet.profit"), hidden ? "•••••" : AmountFormatting.nativeDisplay(net)) }.buttonStyle(.pressAnimation(scaleTo: 0.975))
          }
          stat(L.t("perps.trade_details_sheet.date"), tradeDate(fill.time), highlighted: true)
        }
      }.padding(.horizontal, 24).padding(.vertical, 36)
    }.presentationDetents([.medium, .large])
  }
}

struct PerpsAboutSheet: View {
  let symbol: String
  let name: String?
  let description: String?
  let iconURL: URL?
  var body: some View {
    ZStack { perpsBackground.ignoresSafeArea()
      VStack(alignment: .leading, spacing: 20) {
        RainbowCoinIcon(icon: iconURL, symbol: symbol, size: 44)
        RText(name ?? symbol, .heading26)
        if let description { RText(description, .body17, weight: .medium, token: .labelTertiary) }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.vertical, 36)
    }.presentationDetents([.medium, .large])
  }
}

struct PerpsExplainSheet: View {
  @Environment(\.dismiss) private var dismiss
  @State private var step = 0
  private var subtitles: [String] {
    (1...3).map { L.t("perps.explain_sheet.steps.step_\($0).subtitle_parts.0") }
  }
  var body: some View {
    ZStack { Color(hex: 0x171E20).ignoresSafeArea()
      VStack(spacing: 24) {
        RText(L.t("perps.common.title"), .title20, weight: .black)
        GeometryReader { geometry in
          let width = geometry.size.width
          ZStack {
            if step == 0 {
              Image("PerpsExplainerOrb").resizable().scaledToFit()
                .frame(width: width, height: width - 28).offset(y: 32)
              LinearGradient(colors: [Color(hex: 0x171E20), Color(hex: 0x171E20).opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(width: width, height: 100).offset(y: 32 - width / 2 + 50)
            } else if step == 1 {
              Image("PerpsExplainerLongShort").resizable().scaledToFit()
                .frame(width: width + 224, height: 320).offset(y: 36)
              LinearGradient(colors: [Color(hex: 0x171E20).opacity(0), Color(hex: 0x171E20)], startPoint: .top, endPoint: .bottom)
                .frame(width: width + 24, height: 150).offset(y: 36 + width / 2 - 75)
            } else {
              Image("PerpsExplainerLeverage").resizable().scaledToFit().frame(width: width, height: 240)
            }
          }.frame(width: width, height: 280)
        }.frame(height: 280)
        if step == 1 {
          (Text(L.t("perps.explain_sheet.steps.step_2.title_parts.0") + " ").foregroundColor(RColor.label)
           + Text(L.t("perps.explain_sheet.steps.step_2.title_parts.1") + " ").foregroundColor(.green50)
           + Text(L.t("perps.explain_sheet.steps.step_2.title_parts.2") + " ").foregroundColor(RColor.label)
           + Text(L.t("perps.explain_sheet.steps.step_2.title_parts.3")).foregroundColor(.red50))
            .font(.custom(RainbowWeight.heavy.rawValue, size: 44))
            .tracking(RainbowType.heading44.tracking)
            .multilineTextAlignment(.center)
            .modifier(CapsizeTrim(size: 44, lineHeight: RainbowType.heading44.lineHeight))
            .frame(maxWidth: 200)
        } else {
          RText(L.t("perps.explain_sheet.steps.step_\(step + 1).title_parts.0"), .heading44, weight: .heavy, align: .center)
        }
        RText(subtitles[step], RainbowType(size: 17, lineHeight: 23, tracking: 0.37, weight: .semibold), token: .labelTertiary, align: .center)
          .frame(maxWidth: step == 1 ? 260 : 266)
        Spacer()
        HStack(spacing: 6) { ForEach(0..<3) { index in Circle().fill(index == step ? perpsGreen : RColor.labelQuaternary).frame(width: 6, height: 6) } }
        Button { if step < 2 { step += 1 } else { dismiss() } } label: { RText(L.t(step == 2 ? "perps.explain_sheet.got_it" : "perps.explain_sheet.next"), .title20, weight: .black, color: .black).frame(maxWidth: .infinity).frame(height: 48).background(perpsGreen, in: RoundedRectangle(cornerRadius: 16)) }.buttonStyle(.pressAnimation(scaleTo: 0.96))
      }.padding(24).frame(maxHeight: 675)
    }.environment(\.colorScheme, .dark).rainbowColorMode(.dark)
  }
}

private struct PerpsTradeRow: View {
  let fill: PerpsFill
  let order: PerpsHistoricalOrder.Order?
  let market: PerpsMarket?
  let showIcon: Bool
  var body: some View {
    HStack(spacing: 10) {
      if showIcon { if let market { marketIcon(market, size: 36) } else { RainbowCoinIcon(icon: nil, symbol: fill.coin, size: 36) } }
      VStack(spacing: 12) {
        HStack { RText(tradeDescription(fill, order), .caption13, weight: .semibold, token: .labelTertiary); Spacer(); RText(tradeDate(fill.time), .caption13, token: .labelQuaternary) }
        HStack { RText("\(AmountFormatting.nativeDisplay(decimal(fill.sz) * decimal(fill.px))) @ \(usd(fill.px))", .body17, weight: .semibold); Spacer(); if decimal(fill.closedPnl) != 0 { RText(AmountFormatting.nativeDisplay(decimal(fill.closedPnl) - decimal(fill.fee)), .body17, weight: .semibold, color: decimal(fill.closedPnl) >= 0 ? RColor.positive : RColor.negative) } }
      }.padding(.vertical, 16)
    }
  }
}

@MainActor private func matchedTrades(_ store: PerpsStore) -> [PerpsFill] {
  let ids = Set(store.historicalOrders.map { $0.order.oid })
  return store.fills.filter { ids.contains($0.oid) }
}
private func tradeDescription(_ fill: PerpsFill, _ order: PerpsHistoricalOrder.Order?) -> String {
  if let order, order.isPositionTpsl {
    if order.orderType.contains("Take Profit") { return L.t("perps.history.trade_execution.take_profit_executed") }
    if order.orderType.contains("Stop") { return L.t("perps.history.trade_execution.stop_loss_executed") }
  }
  let buy = order?.side == "B", start = Double(fill.startPosition) ?? 0
  if (buy && start >= 0) || (!buy && start <= 0) { return L.t(buy ? "perps.history.trade_execution.long_opened" : "perps.history.trade_execution.short_opened") }
  return L.t(buy ? "perps.history.trade_execution.short_closed" : "perps.history.trade_execution.long_closed")
}
private func marketIcon(_ market: PerpsMarket, size: CGFloat) -> some View { RainbowCoinIcon(icon: market.metadata?.iconUrl.flatMap(URL.init(string:)), symbol: market.symbol, size: size) }
private var separator: some View { Rectangle().fill(RColor.separatorSecondary).frame(height: 1) }
private func pill(_ text: String) -> some View { RText(text, .sub15, weight: .heavy, token: .labelTertiary).padding(.horizontal, 6).frame(height: 24).background(perpsNeutralPill, in: RoundedRectangle(cornerRadius: 10)) }
private func sectionHeader(_ title: String, expanded: Binding<Bool>) -> some View { Button { expanded.wrappedValue.toggle() } label: { HStack { RText(title, .title20, weight: .heavy); Spacer(); Image(systemName: expanded.wrappedValue ? "chevron.up" : "chevron.down").foregroundStyle(perpsGreen) } }.buttonStyle(.pressAnimation(scaleTo: 0.98)) }
private func stat(_ title: String, _ value: String, highlighted: Bool = false) -> some View { HStack { RText(title, .body17, weight: .semibold, token: .labelSecondary); Spacer(); RText(value, .body17, weight: .medium) }.padding(.horizontal, 10).frame(height: 36).background(highlighted ? perpsGreen.opacity(0.03) : .clear, in: RoundedRectangle(cornerRadius: 14)) }
private func decimal(_ value: String) -> Decimal { Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")) ?? 0 }
private func usd(_ value: String) -> String { AmountFormatting.nativeDisplay(decimal(value)) }
private func usdProduct(_ a: String, _ b: String) -> String { AmountFormatting.nativeDisplay(decimal(a) * decimal(b)) }
private func percent(_ value: String) -> String { "\(AmountFormatting.plainString(decimal(value) * 100))%" }
private func tradeDate(_ time: Int64) -> String { Date(timeIntervalSince1970: Double(time) / 1000).formatted(.dateTime.month(.abbreviated).day().hour().minute()) }
