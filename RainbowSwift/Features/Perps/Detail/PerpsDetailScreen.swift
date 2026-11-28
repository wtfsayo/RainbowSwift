// Port of src/features/perps/screens/perp-detail-screen/PerpDetailScreen.tsx
// SlackSheet: dark #15171A, horizontal 24, top 96, gap 28, footer 92 + safe area
// ├─ name: icon 44, gap 20; name 22 and Perp pill height 24 radius 10
// ├─ Chart: full bleed 24, timeframe selector
// ├─ position and trigger orders (when present)
// ├─ separator, About (expanded): stat rows height 36, gap 4, radius 14
// └─ separator, History (expanded): rows 68, first 10 and More
// Trade history screen and rows: Features/Perps/History/PerpsTradeHistoryScreen.swift
// About sheet: horizontal 24, vertical 36, gap 20, icon 44
// Explain sheet: 3 steps, panel height 675, title 44, subtitle 17
import SwiftUI

let perpsBackground = Color(uiColor: UIColor { traits in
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
  var initialMarket: PerpsMarket? = nil
  @Environment(PerpsStore.self) private var store
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @State private var aboutExpanded = true
  @State private var historyExpanded = true
  @State private var showAll = false
  @State private var selectedTrade: PerpsTrade?
  @State private var showNewPosition = false
  @State private var historyError: String?
  @State private var showClosePosition = false
  @State private var showAddPosition = false
  @State private var showDeposit = false
  @State private var showTakeProfit = false
  @State private var showStopLoss = false
  @State private var cancellingOrders: Set<Int64> = []
  @State private var orderError: String?
  @State private var annotation: PerpsAnnotation?
  @State private var showAbout = false
  @State private var descriptionHasThreeLines = false

  private var market: PerpsMarket? { store.markets.first { $0.symbol == symbol } ?? initialMarket }
  private var position: PerpsClearinghouse.PositionEntry.Position? {
    store.accounts.values.flatMap(\.assetPositions).map(\.position).first { $0.coin == symbol && (Decimal(string: $0.szi) ?? 0) != 0 }
  }
  private var triggerOrders: [PerpsOpenOrder] {
    store.openOrders.filter { $0.coin == symbol && ($0.orderType.contains("Take Profit") || $0.orderType.contains("Stop")) }
  }
  private var trades: [PerpsTrade] { perpsTrades(store).filter { $0.fill.coin == symbol } }

  var body: some View {
    ZStack(alignment: .bottom) {
      perpsBackground.ignoresSafeArea()
      if let market {
        ScrollView(showsIndicators: false) {
          VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 20) {
              marketIcon(market, size: 44)
              HStack(spacing: 8) {
                RText(market.metadata?.name ?? symbol, .heading22, weight: .heavy, token: .labelSecondary)
                pill(L.t("perps.about.perp"))
                if let position {
                  pill("\(position.leverage.value)x")
                  let isLong = (Double(position.szi) ?? 0) >= 0
                  let sideColor = isLong ? RColor.positive : RColor.negative
                  RText(L.t(isLong ? "perps.position_side.long" : "perps.position_side.short"), .sub15, weight: .heavy, color: sideColor)
                    .padding(.horizontal, 6.5).frame(height: 24)
                    .background(sideColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(sideColor.opacity(0.16), lineWidth: 5 / 3))
                }
              }
            }
            PerpsPriceChart(symbol: symbol, price: market.price)
              .padding(.horizontal, -24)
            if let position {
              positionCards(position, market: market)
              separator
              VStack(alignment: .leading, spacing: 12) {
                RText(L.t("perps.trigger_orders.title"), .title20, weight: .heavy)
                ForEach(triggerOrders) { order in
                  let takeProfit = order.orderType.contains("Take Profit")
                  let positionSize = abs(perpsDecimal(position.szi))
                  let orderSize = perpsDecimal(order.sz) == 0 ? positionSize : abs(perpsDecimal(order.sz))
                  let percentage = positionSize > 0 ? orderSize / positionSize * 100 : 0
                  let difference = perpsDecimal(order.triggerPx) - perpsDecimal(position.entryPx ?? "0")
                  let projected = orderSize * difference * (perpsDecimal(position.szi) > 0 ? 1 : -1)
                  HStack {
                    VStack(alignment: .leading, spacing: 12) {
                      HStack(spacing: 5) {
                        RText(takeProfit ? "􀑁" : "􁘳", .mini11, weight: .heavy, color: takeProfit ? RColor.positive : RColor.negative)
                        RText(L.t(takeProfit ? "perps.trigger_orders.take_profit" : "perps.trigger_orders.stop_loss"), .caption13, weight: .bold, token: .labelSecondary)
                      }
                      HStack(spacing: 8) {
                        RText(usd(order.triggerPx), .body17, weight: .heavy)
                        HStack(spacing: 4) {
                          RText(L.t("perps.trigger_orders.sell"), .body17, weight: .bold, token: .labelTertiary)
                          RText("\(AmountFormatting.plainString(percentage))%", .body17, weight: .bold, token: .labelSecondary)
                        }
                      }
                      HStack(spacing: 5) {
                        RText(L.t(takeProfit ? "perps.trigger_orders.gain" : "perps.trigger_orders.loss"), .caption13, weight: .bold, token: .labelTertiary)
                        RText(AmountFormatting.nativeDisplay(projected), .caption13, weight: .bold, color: takeProfit ? RColor.positive : RColor.negative)
                      }
                    }
                    Spacer()
                    Button { Task { await cancel(order, market: market) } } label: {
                      if cancellingOrders.contains(order.oid) { ProgressView().tint(perpsGreen).frame(width: 44, height: 44) }
                      else { RText("􀈒", .body17, weight: .heavy, color: perpsGreen).frame(width: 44, height: 44) }
                    }.disabled(cancellingOrders.contains(order.oid)).accessibilityLabel(L.t("button.delete"))
                  }.padding(20)
                    .background(colorScheme == .dark ? Color(hex: 0x171E20) : Color(hex: 0x09111F).opacity(0.02), in: RoundedRectangle(cornerRadius: 28))
                    .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(colorScheme == .dark ? perpsGreen.opacity(0.08) : Color(hex: 0x09111F).opacity(0.02), lineWidth: 2))
                    .transition(.opacity)
                }
                .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.1), value: triggerOrders.map(\.oid))
                VStack(spacing: 12) {
                  Button {
                    if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) { showTakeProfit = true }
                  } label: {
                    HStack { RText(L.t("perps.trigger_orders.add_take_profit"), .title20, weight: .heavy, color: perpsGreen); Spacer(); Image(systemName: "plus.circle.fill") }
                      .padding(20).frame(maxWidth: .infinity).background(perpsGreen.opacity(0.08), in: RoundedRectangle(cornerRadius: 28))
                  }.disabled(triggerOrders.contains { $0.orderType.contains("Take Profit") })
                  Button {
                    if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) { showStopLoss = true }
                  } label: {
                    HStack { RText(L.t("perps.trigger_orders.add_stop_loss"), .title20, weight: .heavy, color: perpsGreen); Spacer(); Image(systemName: "plus.circle.fill") }
                      .padding(20).frame(maxWidth: .infinity).background(perpsGreen.opacity(0.08), in: RoundedRectangle(cornerRadius: 28))
                  }.disabled(triggerOrders.contains { $0.orderType.contains("Stop") })
                }
              }
            }
            separator
            sectionHeader(L.t("perps.about.title"), expanded: $aboutExpanded) { marketIcon(market, size: 24) }
            if aboutExpanded {
              VStack(spacing: 16) {
                if let description = annotation?.description, !description.isEmpty {
                  Button { if descriptionHasThreeLines { showAbout = true } } label: {
                    RText(description, RainbowType(size: 17, lineHeight: 25.5, tracking: 0.37, weight: .medium), token: .labelTertiary, numberOfLines: 3)
                      .frame(maxWidth: .infinity, alignment: .leading)
                      .background(alignment: .topLeading) {
                        RText(description, RainbowType(size: 17, lineHeight: 25.5, tracking: 0.37, weight: .medium), token: .labelTertiary)
                          .fixedSize(horizontal: false, vertical: true)
                          .hidden()
                          .background(GeometryReader { proxy in
                            Color.clear.onAppear { descriptionHasThreeLines = proxy.size.height > FontMetrics.capHeight(17) + 1.5 * 25.5 }
                              .onChange(of: proxy.size.height) { _, height in
                                descriptionHasThreeLines = height > FontMetrics.capHeight(17) + 1.5 * 25.5
                              }
                          })
                      }
                      .padding(20)
                      .background {
                        RoundedRectangle(cornerRadius: 26).fill(perpsBackground)
                          .overlay(RoundedRectangle(cornerRadius: 26).fill(perpsGreen.opacity(0.03)))
                      }
                      .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(perpsGreen.opacity(0.02), lineWidth: 5 / 3))
                      .overlay(alignment: .bottomTrailing) {
                        if descriptionHasThreeLines {
                          let background = perpsBackground.overlay(perpsGreen.opacity(0.03))
                          HStack(spacing: 0) {
                            LinearGradient(colors: [.clear, perpsBackground], startPoint: .leading, endPoint: .trailing)
                              .overlay(LinearGradient(colors: [.clear, perpsGreen.opacity(0.03)], startPoint: .leading, endPoint: .trailing))
                              .frame(width: 100, height: 26)
                            HStack(spacing: 4) {
                              RText(L.t("perps.about.read_more"), .sub15, weight: .bold, color: perpsGreen)
                              RText("􀯻", RainbowType(size: 12, lineHeight: 16, tracking: 0, weight: .heavy), color: perpsGreen)
                            }.frame(height: 26).background(background)
                          }.padding(.trailing, 14).padding(.bottom, 12)
                        }
                      }
                  }.buttonStyle(.pressAnimation(scaleTo: 0.97)).disabled(!descriptionHasThreeLines)
                }
                VStack(spacing: 4) {
                  aboutStat("􀬎", L.t("perps.about.asset_type"), L.t("perps.about.perp"), highlighted: true)
                  aboutStat("􀐞", L.t("perps.about.platform"), "Hyperliquid", logo: "HyperliquidLogo")
                  aboutStat("􀉭", L.t("perps.about.market_deployer"), deployerName(market.dex), highlighted: true, logo: deployerLogo(market.dex))
                  aboutStat("􀣉", L.t("perps.about.volume_24h"), compactUSD(perpsDecimal(market.context.dayNtlVlm)))
                  aboutStat("􀘾", L.t("perps.about.open_interest"), compactUSD(perpsDecimal(market.context.openInterest) * perpsDecimal(market.price)), highlighted: true)
                  aboutStat("􀓞", L.t("perps.about.funding"), percent(market.context.funding))
                }
              }
            }
            separator
            sectionHeader(L.t("perps.history.title"), expanded: $historyExpanded) { RText("􀐫", .title20, weight: .heavy, color: perpsGreen).frame(width: 24, height: 24) }
            if historyExpanded {
              if let historyError { RText(historyError, .caption13, color: RColor.negative) }
              else if trades.isEmpty { RText(L.t("perps.history.no_trades"), .body17, weight: .heavy, token: .labelQuaternary).frame(maxWidth: .infinity).padding(.vertical, 28) }
              else {
                VStack(spacing: 0) {
                  ForEach(Array((showAll ? trades : Array(trades.prefix(10))).enumerated()), id: \.element.id) { index, trade in
                    if index > 0 { separator }
                    Button { selectedTrade = trade } label: { PerpsTradeRow(trade: trade, market: market, showIcon: false) }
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
        HStack(spacing: 12) {
          if position != nil {
            Button { showClosePosition = true } label: {
              RText(L.t("perps.common.close"), .title20, weight: .black, color: colorScheme == .dark ? .black : .white)
                .frame(maxWidth: .infinity).frame(height: 48).background(perpsGreen, in: RoundedRectangle(cornerRadius: 16))
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            Button { showAddPosition = true } label: {
              RText(L.t("perps.common.add"), .title20, weight: .black, color: colorScheme == .dark ? .black : .white)
                .frame(maxWidth: .infinity).frame(height: 48).background(perpsGreen, in: RoundedRectangle(cornerRadius: 16))
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          } else {
            Button {
              if app.userAssets?.isEmpty == true { router.presentBuy() }
              else if store.availableBalance == 0 {
                showDeposit = true
              } else { showNewPosition = true }
            } label: {
              let label = app.userAssets?.isEmpty == true ? "perps.actions.fund_wallet" : store.availableBalance == 0 ? "perps.deposit.title" : "perps.actions.open_position"
              RText(L.t(label), .title20, weight: .black, color: colorScheme == .dark ? .black : .white)
                .frame(maxWidth: .infinity).frame(height: 48).background(perpsGreen, in: RoundedRectangle(cornerRadius: 16))
            }.disabled(store.availableBalance == nil && app.userAssets?.isEmpty != true).buttonStyle(.pressAnimation(scaleTo: 0.96))
          }
        }.padding(.horizontal, 24).padding(.bottom, 12).background(perpsBackground)
      } else if store.isLoading { ProgressView().tint(RColor.label) }
      else { EmptyView() }
    }
    .sheet(isPresented: $showAbout) {
      PerpsAboutSheet(symbol: symbol, name: annotation?.displayName ?? market?.metadata?.name, description: annotation?.description, iconURL: market?.metadata?.iconUrl.flatMap(URL.init(string:)))
    }
    .task(id: symbol) {
      annotation = try? await HyperliquidInfoClient().request(["type": "perpAnnotation", "coin": symbol], as: PerpsAnnotation.self)
    }
    .sheet(item: $selectedTrade) { trade in PerpsTradeDetailsSheet(trade: trade) }
    .sheet(isPresented: $showNewPosition) {
      PerpsNewPositionScreen(symbol: symbol)
        .onAppear { store.isNewPositionScreenActive = true }
        .onDisappear { store.isNewPositionScreenActive = false }
    }
    .panModalSheet(isPresented: $showClosePosition, longFormHeight: .content, cornerRadius: 0, background: .clear, showsHandle: false) {
      if let position { PerpsClosePositionSheet(position: position).panModalContent() }
    }
    .panModalSheet(isPresented: $showAddPosition, longFormHeight: .content, cornerRadius: 0, background: .clear, showsHandle: false, avoidsKeyboard: true) {
      if let position, let market { PerpsAddToPositionSheet(market: market, position: position).panModalContent() }
    }
    .sheet(isPresented: $showDeposit) { NavigationStack { PerpsDepositScreen() } }
    .panModalSheet(isPresented: $showTakeProfit, longFormHeight: .content, cornerRadius: 0, background: .clear, showsHandle: false, avoidsKeyboard: true) {
      if let position, let market { PerpsTriggerOrderSheet(market: market, position: position, takeProfit: true).panModalContent() }
    }
    .panModalSheet(isPresented: $showStopLoss, longFormHeight: .content, cornerRadius: 0, background: .clear, showsHandle: false, avoidsKeyboard: true) {
      if let position, let market { PerpsTriggerOrderSheet(market: market, position: position, takeProfit: false).panModalContent() }
    }
    .alert(L.t("perps.trigger_orders.cancel_failed"), isPresented: Binding(get: { orderError != nil }, set: { if !$0 { orderError = nil } })) {
      Button("OK", role: .cancel) { orderError = nil }
    } message: { Text(orderError ?? "") }
    .watchingModeAlert(inSheet: true)
    .task(id: app.account?.address) {
      guard let address = app.account?.address else { return }
      if store.markets.isEmpty { await store.refresh(address: address) }
      do { try await store.refreshHistory(address: address); try await store.refreshOrders(address: address); historyError = nil }
      catch { historyError = error.localizedDescription }
    }
  }

  private func deployerName(_ dex: String) -> String {
    switch dex {
    case "": "Hyperliquid"
    case "xyz": "Trade XYZ"
    case "para": "Paragon"
    case "io": "Entropy"
    case "mkts": "Markets by Kinetiq"
    default: store.dexNames[dex] ?? dex
    }
  }

  private func deployerLogo(_ dex: String) -> String? {
    switch dex {
    case "": "HyperliquidLogo"
    case "xyz": "PerpsDeployerXYZ"
    case "para": "PerpsDeployerPara"
    case "io": "PerpsDeployerIO"
    case "mkts": "PerpsDeployerMkts"
    default: nil
    }
  }

  private func positionCards(_ position: PerpsClearinghouse.PositionEntry.Position, market: PerpsMarket) -> some View {
    let pnl = perpsDecimal(position.unrealizedPnl)
    let equity = perpsDecimal(position.marginUsed) + (position.leverage.type == "isolated" ? 0 : pnl)
    let pnlColor = pnl > 0 ? RColor.positive : pnl < 0 ? RColor.negative : RColor.labelTertiary
    let mark = Double(market.price) ?? 0
    let liquidation = position.liquidationPx.flatMap(Double.init)
    let distance = liquidation.flatMap { mark > 0 ? ($0 / mark - 1) * 100 : nil }
    let close = distance.map { abs($0) < 2 } ?? false
    let lightFill = Color(hex: 0x09111F).opacity(0.02)
    return VStack(spacing: 16) {
      VStack(spacing: 14) {
        HStack {
          RText(L.t("perps.positions.position_value"), .body17, weight: .bold, token: colorScheme == .dark ? .labelSecondary : .labelTertiary)
          Spacer()
          RText(String(format: "%@ %.2f%%", pnl > 0 ? "􀄨" : "􀄩", abs((Double(position.returnOnEquity) ?? 0) * 100)), .body17, weight: .heavy, color: pnlColor)
        }
        HStack {
          RText(AmountFormatting.nativeDisplay(equity), .heading22, weight: .heavy, color: colorScheme == .dark ? RColor.label : perpsGreen)
          Spacer()
          RText((pnl > 0 ? "+" : "-") + AmountFormatting.nativeDisplay(abs(pnl)), .heading22, weight: .heavy, color: pnlColor)
        }
      }.padding(20)
        .background(colorScheme == .dark ? Color(hex: 0x171E20) : perpsGreen.opacity(0.08), in: RoundedRectangle(cornerRadius: 28))
        .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(perpsGreen.opacity(0.05), lineWidth: colorScheme == .dark ? 2 : 5 / 3))
      VStack(spacing: 16) {
        HStack {
          VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
              if close { RText("􀇿", .caption13, weight: .semibold, color: RColor.negative) }
              RText(L.t("perps.positions.liquidation_price"), .body17, weight: .semibold, token: .labelSecondary)
            }
            if let distance {
              HStack(spacing: 5) {
                RText(String(format: "%.2f%%", distance), .caption13, weight: .heavy, color: close ? RColor.negative : RColor.labelSecondary)
                RText(L.t("perps.new_position.from_current_price"), .caption13, weight: .bold, token: .labelTertiary)
              }
            }
          }
          Spacer()
          RText(position.liquidationPx.map(perpsAssetPrice) ?? L.t("perps.common.not_available"), .body17, weight: .bold)
        }
        separator
        positionDetailRow(L.t("perps.positions.mark_price_full"), perpsAssetPrice(market.price))
        separator
        positionDetailRow(L.t("perps.positions.entry_price"), position.entryPx.map(perpsAssetPrice) ?? L.t("perps.common.not_available"))
        separator
        positionDetailRow(L.t("perps.positions.funding"), (perpsDecimal(position.cumFunding.sinceOpen) > 0 ? "-" : "") + AmountFormatting.nativeDisplay(abs(perpsDecimal(position.cumFunding.sinceOpen))))
      }.padding(20)
        .background(colorScheme == .dark ? Color(hex: 0x171E20) : lightFill, in: RoundedRectangle(cornerRadius: 28))
        .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(colorScheme == .dark ? perpsGreen.opacity(0.06) : lightFill, lineWidth: colorScheme == .dark ? 2 : 5 / 3))
    }
  }

  private func positionDetailRow(_ title: String, _ value: String) -> some View {
    HStack {
      RText(title, .body17, weight: .semibold, token: .labelSecondary)
      Spacer()
      RText(value, .body17, weight: .bold)
    }
  }

  @MainActor private func cancel(_ order: PerpsOpenOrder, market: PerpsMarket) async {
    guard !cancellingOrders.contains(order.oid), order.oid >= 0, let account = app.account else { return }
    cancellingOrders.insert(order.oid)
    defer { cancellingOrders.remove(order.oid) }
    do {
      let id = try await HyperliquidExchangeClient.shared.assetID(symbol: market.symbol, dex: market.dex)
      try await HyperliquidExchangeClient.shared.cancel(asset: id, orderID: UInt64(order.oid), address: account.address)
      try await store.refreshOrders(address: account.address)
    } catch { orderError = error.localizedDescription }
  }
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
  @AppStorage("chartSettings.perpsIndicators") private var showIndicators = true
  private var position: PerpsClearinghouse.PositionEntry.Position? {
    store.accounts.values.flatMap(\.assetPositions).map(\.position).first { $0.coin == symbol && perpsDecimal($0.szi) != 0 }
  }
  private var indicators: [ChartPriceIndicator] {
    guard showIndicators, let position else { return [] }
    var result: [ChartPriceIndicator] = []
    if let price = position.liquidationPx.flatMap(Double.init), price.isFinite {
      result.append(ChartPriceIndicator(label: "LIQ", price: price, color: Color(rnRed: 250, green: 83, blue: 67)))
    }
    let orders = store.openOrders.filter { $0.coin == symbol && $0.isPositionTpsl }
    if let order = orders.last(where: { $0.orderType == "Stop Limit" || $0.orderType == "Stop Market" }),
       let price = Double(order.triggerPx), price.isFinite {
      result.append(ChartPriceIndicator(label: "SL", price: price, color: Color(hex: 0xFFA500)))
    }
    if let order = orders.last(where: { $0.orderType == "Take Profit Limit" || $0.orderType == "Take Profit Market" }),
       let price = Double(order.triggerPx), price.isFinite {
      result.append(ChartPriceIndicator(label: "TP", price: price, color: Color(hex: 0x3ECFAD)))
    }
    return result
  }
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
      }.opacity(inspecting ? 0 : 1)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottomTrailing) {
          if position != nil {
            let chartAccent = colorScheme == .dark ? Color(hex: 0x677483) : RColor.labelSecondary
            Button { UIImpactFeedbackGenerator(style: .medium).impactOccurred(); showIndicators.toggle() } label: {
              RText("􁣃", RainbowType(size: 12, lineHeight: 16, tracking: 0, weight: .black), weight: .black, token: showIndicators ? .labelTertiary : .labelQuaternary)
                .frame(width: 32, height: 32)
                .background(showIndicators ? (colorScheme == .dark ? Color(hex: 0x22262B) : Color.white) : .clear, in: Circle())
                .shadow(color: showIndicators && colorScheme == .light ? Color.black.opacity(0.1) : .clear, radius: 3, y: 2)
                .overlay(Circle().strokeBorder(colorScheme == .dark && showIndicators ? chartAccent.opacity(0.08) : .clear, lineWidth: 2))
                .padding(4).background(colorScheme == .dark ? Color.white.opacity(0.08) : .clear, in: Circle())
                .overlay(Circle().strokeBorder(chartAccent.opacity(colorScheme == .dark ? 0.08 : 0.03), lineWidth: 5 / 3))
            }.opacity(inspecting ? 0 : 1).allowsHitTesting(!inspecting)
              .padding(.trailing, 20).offset(y: 9)
          }
        }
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
            currency: .usd, indicators: indicators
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

struct PerpsTradeDetailsSheet: View {
  let trade: PerpsTrade
  @Environment(\.colorScheme) private var colorScheme
  @Environment(PerpsStore.self) private var store
  @State private var cardIndex = 0
  @State private var visibleCard: Int? = 0
  @State private var shareImage: UIImage?
  @State private var showingShare = false
  @State private var sharing = false
  @State private var hidden = false
  private var fill: PerpsFill { trade.fill }
  private var net: Decimal { trade.netPnl }
  private var opening: Bool { fill.dir.contains("Open") }
  private var entry: Decimal? {
    let pnl = perpsDecimal(fill.closedPnl), size = perpsDecimal(fill.sz)
    guard pnl != 0, size != 0 else { return nil }
    return perpsDecimal(fill.px) - pnl / (fill.side == "B" ? -size : size)
  }
  var body: some View {
    ZStack { perpsBackground.ignoresSafeArea()
      ScrollView {
      VStack(spacing: 20) {
        GeometryReader { geometry in
          ZStack(alignment: .top) {
            PerpsTradeDetailsGraphic(trade: trade)
            ScrollView(.horizontal, showsIndicators: false) {
              HStack(spacing: 8) {
                ForEach(0..<6) { index in
                  PerpsPnlShareCard(trade: trade, market: store.markets.first { $0.symbol == fill.coin }, character: index, width: max(1, geometry.size.width - 16))
                    .id(index)
                }
              }
              .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 24, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
            .scrollPosition(id: $visibleCard)
            .onChange(of: visibleCard) { _, index in
              if let index { cardIndex = index }
            }
            .padding(.top, 32)
          }
          .frame(width: geometry.size.width + 32)
          .offset(x: -16)
        }.frame(height: 245)
        Button { Task { await share() } } label: {
          Group {
            if sharing {
              ProgressView().tint(colorScheme == .dark ? .black : .white)
            } else {
              Label(L.t("button.share"), systemImage: "square.and.arrow.up")
                .font(.custom(RainbowWeight.black.rawValue, size: 20))
                .foregroundStyle(colorScheme == .dark ? .black : .white)
            }
          }.frame(maxWidth: .infinity).frame(height: 48).background(perpsGreen, in: Capsule())
        }.disabled(sharing)
        RText(trade.executionType.description, .heading26, weight: .heavy)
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
      }
    }.presentationDetents([.medium, .large])
      .sheet(isPresented: $showingShare) { if let shareImage { PerpsShareActivity(image: shareImage) } }
  }

  @MainActor private func share() async {
    guard !sharing else { return }
    sharing = true
    defer { sharing = false }
    await Task.yield()
    let market = store.markets.first { $0.symbol == fill.coin }
    var capturedIcon: UIImage?
    if let url = market?.metadata?.iconUrl.flatMap(URL.init(string:)),
       let (data, _) = try? await URLSession.shared.data(from: url) {
      capturedIcon = UIImage(data: data)
    }
    let scale = UIScreen.main.scale
    let renderer = ImageRenderer(content: PerpsPnlShareCard(trade: trade, market: market, character: cardIndex, width: 1200 / scale, capture: true, capturedIcon: capturedIcon))
    renderer.scale = scale
    if let image = renderer.uiImage { shareImage = image; showingShare = true }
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

private func marketIcon(_ market: PerpsMarket, size: CGFloat) -> some View { RainbowCoinIcon(icon: market.metadata?.iconUrl.flatMap(URL.init(string:)), symbol: market.symbol, size: size) }
private var separator: some View { Rectangle().fill(RColor.separatorSecondary).frame(height: 1) }
private func pill(_ text: String) -> some View { RText(text, .sub15, weight: .heavy, token: .labelTertiary).padding(.horizontal, 6).frame(height: 24).background(perpsNeutralPill, in: RoundedRectangle(cornerRadius: 10)) }
private func sectionHeader<Icon: View>(_ title: String, expanded: Binding<Bool>, @ViewBuilder icon: () -> Icon) -> some View { Button { expanded.wrappedValue.toggle() } label: { HStack(spacing: 10) { icon(); RText(title, .title20, weight: .heavy); Spacer(); RText("􀆈", .body17, weight: .heavy, color: perpsGreen).frame(width: 24, height: 14).rotationEffect(.degrees(expanded.wrappedValue ? 0 : -90)) } }.buttonStyle(.pressAnimation(scaleTo: 0.98)) }
private func stat(_ title: String, _ value: String, highlighted: Bool = false) -> some View { HStack { RText(title, .body17, weight: .semibold, token: .labelSecondary); Spacer(); RText(value, .body17, weight: .medium) }.padding(.horizontal, 10).frame(height: 36).background(highlighted ? perpsGreen.opacity(0.03) : .clear, in: RoundedRectangle(cornerRadius: 14)) }
private struct PerpsAnnotation: Decodable { let displayName: String?; let description: String? }
private func aboutStat(_ icon: String, _ title: String, _ value: String, highlighted: Bool = false, logo: String? = nil) -> some View {
  HStack(spacing: 12) {
    RText(icon, .sub15, weight: .medium, token: .labelSecondary).frame(width: 20)
    RText(title, .body17, weight: .semibold, token: .labelSecondary)
    Spacer()
    if let logo {
      if logo == "HyperliquidLogo" {
        Image(logo).renderingMode(.template).resizable().scaledToFit().foregroundStyle(Color(hex: 0x98FBE4)).frame(width: 10, height: 10)
          .frame(width: 16, height: 16).background(Color(hex: 0x072723), in: RoundedRectangle(cornerRadius: 6))
          .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: 0x1B3833), lineWidth: 1))
      } else {
        Image(logo).resizable().scaledToFit().frame(width: 16, height: 16).clipShape(RoundedRectangle(cornerRadius: 5))
      }
    }
    RText(value, .body17, weight: .medium).lineLimit(1)
  }.padding(.leading, 10).padding(.trailing, 12).frame(height: 36)
    .background(highlighted ? perpsGreen.opacity(0.03) : .clear, in: RoundedRectangle(cornerRadius: 14))
    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(highlighted ? perpsGreen.opacity(0.02) : .clear, lineWidth: 5 / 3))
}
private func compactUSD(_ value: Decimal) -> String {
  let magnitude = abs(value)
  let divisor: Decimal = magnitude >= 1_000_000_000_000 ? 1_000_000_000_000 : magnitude >= 1_000_000_000 ? 1_000_000_000 : magnitude >= 1_000_000 ? 1_000_000 : magnitude >= 1_000 ? 1_000 : 1
  let suffix = divisor == 1_000_000_000_000 ? "T" : divisor == 1_000_000_000 ? "B" : divisor == 1_000_000 ? "M" : divisor == 1_000 ? "K" : ""
  var scaled = magnitude / divisor
  var rounded = Decimal()
  NSDecimalRound(&rounded, &scaled, 2, .plain)
  let formatter = NumberFormatter()
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.numberStyle = .decimal
  formatter.usesGroupingSeparator = suffix.isEmpty
  formatter.minimumFractionDigits = suffix.isEmpty ? 2 : 0
  formatter.maximumFractionDigits = 2
  let formatted = formatter.string(from: NSDecimalNumber(decimal: rounded)) ?? "0"
  return "\(value < 0 ? "-" : "")$\(formatted)\(suffix)"
}
private func usd(_ value: String) -> String { AmountFormatting.nativeDisplay(perpsDecimal(value)) }
private func usdProduct(_ a: String, _ b: String) -> String { AmountFormatting.nativeDisplay(perpsDecimal(a) * perpsDecimal(b)) }
private func percent(_ value: String) -> String { "\(AmountFormatting.plainString(perpsDecimal(value) * 100))%" }
private func tradeDate(_ time: Int64) -> String { Date(timeIntervalSince1970: Double(time) / 1000).formatted(.dateTime.month(.abbreviated).day().hour().minute()) }
