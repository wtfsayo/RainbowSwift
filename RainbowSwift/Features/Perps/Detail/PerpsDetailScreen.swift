// Port of src/features/perps/screens/perp-detail-screen/PerpDetailScreen.tsx
import SwiftUI


struct PerpsDetailScreen: View {
  @Environment(\.colorScheme) private var colorScheme
  let symbol: String
  var initialMarket: PerpsMarket? = nil
  var onOpenPosition: (String) -> Void = { _ in }
  @Environment(\.panModalBottomInset) private var bottomInset
  @Environment(PerpsStore.self) private var store
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @State private var aboutExpanded = true
  @State private var historyExpanded = true
  @State private var showAll = false
  @State private var selectedTrade: PerpsTrade?
  @State private var showClosePosition = false
  @State private var showAddPosition = false
  @State private var showDeposit = false
  @State private var showAddCash = false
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
    store.openOrders.filter { $0.coin == symbol && PerpsRules.triggerKind($0.orderType) != nil }
  }
  private var trades: [PerpsTrade] { perpsTrades(store).filter { $0.fill.coin == symbol } }
  private var hasNoWalletAssets: Bool { perpsHasNoWalletAssets(app.assetStore.userAssets) }

  var body: some View {
    ZStack(alignment: .bottom) {
      perpsBackground.ignoresSafeArea()
      if let market {
        ScrollView(showsIndicators: false) {
          VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 20) {
              marketIcon(market, size: 44)
              HStack(spacing: 8) {
                // PerpsNameRow.tsx:46-49,65-68 appends the base symbol to a distinct annotation name.
                let base = symbol.components(separatedBy: ":").last ?? symbol
                RText(annotation?.displayName ?? base, .heading22, weight: .heavy, token: .labelSecondary)
                if let name = annotation?.displayName, name != base {
                  RText(base, .body17, weight: .bold, token: .labelQuaternary)
                }
                // PerpDetailScreen.tsx:93-118: pills sit in an Inline (space 6) under Bleed vertical 8.
                HStack(spacing: 6) {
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
                }.padding(.vertical, -8)
              }
            }
            // PerpDetailScreen.tsx:193 bleeds the chart 24 horizontally and 8 up.
            PerpsPriceChart(symbol: symbol, price: market.price)
              .padding(.horizontal, -24).padding(.top, -8)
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
                        RText(perpsAssetPrice(order.triggerPx), .body17, weight: .heavy)
                        HStack(spacing: 4) {
                          RText(L.t("perps.trigger_orders.sell"), .body17, weight: .bold, token: .labelTertiary)
                          RText("\(AmountFormatting.plainString(percentage))%", .body17, weight: .bold, token: .labelSecondary)
                        }
                      }
                      HStack(spacing: 5) {
                        RText(L.t(takeProfit ? "perps.trigger_orders.gain" : "perps.trigger_orders.loss"), .caption13, weight: .bold, token: .labelTertiary)
                        RText(perpsFormatUSD(projected), .caption13, weight: .bold, color: takeProfit ? RColor.positive : RColor.negative)
                      }
                    }
                    Spacer()
                    Button { Task { await cancel(order, market: market) } } label: {
                      if cancellingOrders.contains(order.oid) { ProgressView().tint(perpsGreen).frame(width: 44, height: 44) }
                      else { RText("􀈒", .body17, weight: .heavy, color: perpsGreen).frame(width: 44, height: 44) }
                    }.disabled(cancellingOrders.contains(order.oid)).accessibilityLabel(L.t("button.delete"))
                  }.padding(20)
                    .background(colorScheme == .dark ? RColor.Perps.darkCard : RColor.Perps.lightFill, in: RoundedRectangle(cornerRadius: 28))
                    .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(colorScheme == .dark ? perpsGreen.opacity(0.08) : RColor.Perps.lightFill, lineWidth: 2))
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
            // PerpDetailScreen.tsx:203 uses the subtler tertiary separator.
            Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
            // CollapsibleSectionBase.tsx:49-62 keeps its content 24pt below the header.
            VStack(alignment: .leading, spacing: 24) {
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
            }
            separator
            VStack(alignment: .leading, spacing: 24) {
            sectionHeader(L.t("perps.history.title"), expanded: $historyExpanded) { RText("􀐫", .title20, weight: .heavy, color: perpsGreen).frame(width: 24, height: 24) }
            if historyExpanded {
              // HistorySection.tsx:19-27 displays cached trades or "No trades", including after a fetch failure.
              if trades.isEmpty { RText(L.t("perps.history.no_trades"), .body17, weight: .heavy, token: .labelQuaternary).frame(maxWidth: .infinity).padding(.vertical, 28) }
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
          }
          .padding(.horizontal, 24).padding(.top, 96).padding(.bottom, 92 + bottomInset)
          .panModalContent()
          .contentShape(Rectangle())
        }
        .contentShape(Rectangle())
        HStack(spacing: 12) {
          if position != nil {
            Button { showClosePosition = true } label: {
              RText(L.t("perps.common.close"), .title20, weight: .black, color: colorScheme == .dark ? .black : .white)
                .frame(maxWidth: .infinity).frame(height: 48).modifier(PerpsPrimaryFill())
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            Button { showAddPosition = true } label: {
              RText(L.t("perps.common.add"), .title20, weight: .black, color: colorScheme == .dark ? .black : .white)
                .frame(maxWidth: .infinity).frame(height: 48).modifier(PerpsPrimaryFill())
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          } else {
            Button {
              if hasNoWalletAssets {
                if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) { showAddCash = true }
              }
              // hyperliquidAccountStore.ts:54-62 treats missing account data as zero.
              else if (store.availableBalance ?? 0) == 0 {
                showDeposit = true
              } else { onOpenPosition(symbol) }
            } label: {
              let label = hasNoWalletAssets ? "perps.actions.fund_wallet" : (store.availableBalance ?? 0) == 0 ? "perps.deposit.title" : "perps.actions.open_position"
              RText(L.t(label), .title20, weight: .black, color: colorScheme == .dark ? .black : .white)
                .frame(maxWidth: .infinity).frame(height: 48).modifier(PerpsPrimaryFill())
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          }
        }.padding(.horizontal, 24).padding(.bottom, 12 + bottomInset).background(perpsBackground)
          .overlay(alignment: .top) {
            LinearGradient(colors: [.clear, perpsBackground], startPoint: .top, endPoint: .bottom)
              .frame(height: 32).offset(y: -32).allowsHitTesting(false)
          }
      } else if store.isLoading { ProgressView().tint(RColor.label) }
      else { EmptyView() }
    }
    .panModalSheet(isPresented: $showAbout, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      PerpsAboutSheet(symbol: symbol, name: annotation?.displayName ?? market?.metadata?.name, description: annotation?.description, iconURL: market?.metadata?.iconUrl.flatMap(URL.init(string:)))
    }
    .task(id: symbol) {
      do {
        annotation = try await HyperliquidInfoClient().request(["type": "perpAnnotation", "coin": symbol], as: PerpsAnnotation.self)
      } catch {
        if !Task.isCancelled { Log.warn("[perps] annotation lookup failed: \(error.localizedDescription)") }
      }
    }
    .panModalSheet(item: $selectedTrade, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, interactWithScrollView: false, transitionDuration: 0.3, springDamping: 1) { trade in PerpsTradeDetailsSheet(trade: trade) }
    .panModalSheet(isPresented: $showClosePosition, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      if let position { VStack { Spacer(); PerpsClosePositionSheet(position: position) } }
    }
    .panModalSheet(isPresented: $showAddPosition, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1, avoidsKeyboard: true) {
      if let position, let market { VStack { Spacer(); PerpsAddToPositionSheet(market: market, position: position) } }
    }
    .panModalSheet(isPresented: $showDeposit, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, background: perpsBackground, showsHandle: false, interactWithScrollView: false, transitionDuration: 0.3, springDamping: 1) { PerpsDepositScreen() }
    .panModalSheet(isPresented: $showAddCash, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { PerpsAddCashSheet() }
    .panModalSheet(isPresented: $showTakeProfit, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1, avoidsKeyboard: true) {
      if let position, let market { VStack { Spacer(); PerpsTriggerOrderSheet(market: market, position: position, takeProfit: true) } }
    }
    .panModalSheet(isPresented: $showStopLoss, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1, avoidsKeyboard: true) {
      if let position, let market { VStack { Spacer(); PerpsTriggerOrderSheet(market: market, position: position, takeProfit: false) } }
    }
    .alert(L.t("perps.trigger_orders.cancel_failed"), isPresented: Binding(get: { orderError != nil }, set: { if !$0 { orderError = nil } })) {
      Button("OK", role: .cancel) { orderError = nil }
    } message: { Text(orderError ?? "") }
    .watchingModeAlert(inSheet: true)
    .task(id: app.account?.address) {
      guard let address = app.account?.address else { return }
      // hyperliquidAccountStore.ts:41-50 fetches account data independently of market metadata.
      store.restore(address: address)
      if store.availableBalance == nil || store.markets.isEmpty { await store.refresh(address: address) }
      do { try await store.refreshHistory(address: address) }
      catch { if !Task.isCancelled { Log.warn("[perps] history refresh failed: \(error.localizedDescription)") } }
      do { try await store.refreshOrders(address: address) }
      catch { if !Task.isCancelled { Log.warn("[perps] orders refresh failed: \(error.localizedDescription)") } }
    }
  }

  private func deployerName(_ dex: String) -> String {
    PerpsRules.deployer(dex, fallback: store.dexNames[dex]).name
  }

  private func deployerLogo(_ dex: String) -> String? {
    PerpsRules.deployer(dex, fallback: store.dexNames[dex]).logo
  }

  private func positionCards(_ position: PerpsClearinghouse.PositionEntry.Position, market: PerpsMarket) -> some View {
    let pnl = perpsDecimal(position.unrealizedPnl)
    let equity = PerpsRules.equity(position)
    let pnlColor = pnl > 0 ? RColor.positive : pnl < 0 ? RColor.negative : RColor.labelTertiary
    let mark = Double(market.price) ?? 0
    let liquidation = position.liquidationPx.flatMap(Double.init)
    let distance = liquidation.flatMap { mark > 0 ? ($0 / mark - 1) * 100 : nil }
    let close = distance.map { abs($0) < 2 } ?? false
    let lightFill = RColor.Perps.lightFill
    return VStack(spacing: 16) {
      VStack(spacing: 14) {
        HStack {
          RText(L.t("perps.positions.position_value"), .body17, weight: .bold, token: colorScheme == .dark ? .labelSecondary : .labelTertiary)
          Spacer()
          RText(String(format: "%@ %.2f%%", pnl > 0 ? "􀄨" : "􀄩", abs((Double(position.returnOnEquity) ?? 0) * 100)), .body17, weight: .heavy, color: pnlColor)
        }
        HStack {
          RText(perpsFormatUSD(equity), .heading22, weight: .heavy, color: colorScheme == .dark ? RColor.label : perpsGreen)
          Spacer()
          RText((pnl > 0 ? "+" : "-") + perpsFormatUSD(abs(pnl)), .heading22, weight: .heavy, color: pnlColor)
        }
      }.padding(20)
        .background(colorScheme == .dark ? RColor.Perps.darkCard : perpsGreen.opacity(0.08), in: RoundedRectangle(cornerRadius: 28))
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
        positionDetailRow(L.t("perps.positions.funding"), (perpsDecimal(position.cumFunding.sinceOpen) > 0 ? "-" : "") + perpsFormatUSD(abs(perpsDecimal(position.cumFunding.sinceOpen))))
      }.padding(20)
        .background(colorScheme == .dark ? RColor.Perps.darkCard : lightFill, in: RoundedRectangle(cornerRadius: 28))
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
  @Environment(\.scenePhase) private var scenePhase
  let symbol: String
  let price: String
  @Environment(PerpsStore.self) private var store
  @AppStorage(.candleResolution) private var resolutionValue: String
  private var range: PerpsChartRange { PerpsChartRange(rawValue: resolutionValue) ?? .hour }
  @State private var snapSignal = 0
  @State private var historyLoading = false
  @State private var historyExhausted = false
  @State private var candleGeneration = UUID()
  @State private var candles: [PerpsCandle] = []
  @State private var loading = true
  @State private var displayedPrice: Double?
  @State private var displayedChange: Double?
  @State private var inspecting = false
  @State private var error: String?
  @AppStorage(.perpsIndicators) private var showIndicators: Bool
  private var position: PerpsClearinghouse.PositionEntry.Position? {
    store.accounts.values.flatMap(\.assetPositions).map(\.position).first { $0.coin == symbol && perpsDecimal($0.szi) != 0 }
  }
  private var indicators: [ChartPriceIndicator] {
    guard showIndicators, let position else { return [] }
    var result: [ChartPriceIndicator] = []
    if let price = position.liquidationPx.flatMap(Double.init), price.isFinite {
      result.append(ChartPriceIndicator(label: "LIQ", price: price, color: RColor.candleLoss))
    }
    let orders = store.openOrders.filter { $0.coin == symbol && $0.isPositionTpsl }
    if let order = orders.last(where: { PerpsRules.triggerKind($0.orderType, knownOnly: true) == .stopLoss }),
       let price = Double(order.triggerPx), price.isFinite {
      result.append(ChartPriceIndicator(label: "SL", price: price, color: RColor.Perps.chartStopLoss))
    }
    if let order = orders.last(where: { PerpsRules.triggerKind($0.orderType, knownOnly: true) == .takeProfit }),
       let price = Double(order.triggerPx), price.isFinite {
      result.append(ChartPriceIndicator(label: "TP", price: price, color: RColor.Perps.tradeInfo))
    }
    return result
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 20) {
        // ChartPriceLabel.tsx:28-34 and candlestick/utils.ts:44-61 use USD chart precision.
        let chartPrice = displayedPrice ?? Double(price) ?? 0
        RText(chartPrice >= 100_000 ? "$" + AmountFormatting.grouped(AmountFormatting.round(Decimal(chartPrice), places: 0), fractionDigits: 0) : perpsFormatUSD(Decimal(chartPrice)), .heading34, weight: .heavy)
        if let change = displayedChange {
          // ChartPercentChangeLabel.tsx:47-53,87-103 and ChartExpandedStateHeader.tsx:78-100.
          HStack(spacing: 8) {
            HStack(spacing: 2) {
              RText(change > 0 ? "↑" : "↓", .title20, weight: .heavy, color: change >= 0 ? RColor.Legacy.green : RColor.Legacy.red)
              RText(String(format: "%.2f%%", abs(change)), .title20, weight: .heavy, color: change >= 0 ? RColor.Legacy.green : RColor.Legacy.red)
            }
            // ChartExpandedStateHeader.tsx:84-97: the chip bleeds 2 left and 6 vertically, so it adds no row height.
            RText(range.label, .sub15, weight: .bold, token: .labelQuaternary)
              .padding(.horizontal, 7).frame(height: 24)
              .background(colorScheme == .dark ? RColor.Perps.fundingWash : .clear, in: RoundedRectangle(cornerRadius: 10))
              .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(RColor.Perps.neutral.opacity(0.12), lineWidth: 2))
              .padding(.leading, -2).padding(.vertical, -6)
          }
        }
      }.opacity(inspecting ? 0 : 1)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottomTrailing) {
          if position != nil {
            let chartAccent = colorScheme == .dark ? RColor.Perps.neutral : RColor.labelSecondary
            Button { UIImpactFeedbackGenerator(style: .medium).impactOccurred(); showIndicators.toggle() } label: {
              RText("􁣃", RainbowType(size: 12, lineHeight: 16, tracking: 0, weight: .black), weight: .black, token: showIndicators ? .labelTertiary : .labelQuaternary)
                .frame(width: 32, height: 32)
                .background(showIndicators ? (colorScheme == .dark ? RColor.Perps.chartToggleDark : Color.white) : .clear, in: Circle())
                .shadow(color: showIndicators && colorScheme == .light ? RColor.Perps.chartToggleShadow : .clear, radius: 3, y: 2)
                .overlay(Circle().strokeBorder(colorScheme == .dark && showIndicators ? chartAccent.opacity(0.08) : .clear, lineWidth: 2))
                .padding(4).background(colorScheme == .dark ? RColor.Perps.chartToggleOutline : .clear, in: Circle())
                .overlay(Circle().strokeBorder(chartAccent.opacity(colorScheme == .dark ? 0.08 : 0.03), lineWidth: 5 / 3))
            }.opacity(inspecting ? 0 : 1).allowsHitTesting(!inspecting)
              .padding(.trailing, 20).offset(y: 9)
          }
        }
        // Chart.tsx:145,228: header paddingBottom 4 + Box gap 28 above the chart (stack spacing supplies 16).
        .padding(.bottom, 16)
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
            symbol: symbol, accent: colorScheme == .dark ? RColor.Perps.neutral : RColor.labelSecondary, background: perpsBackground,
            onLoadHistory: { Task { await loadHistory() } },
            displayedPrice: $displayedPrice, displayedChange: $displayedChange, isInspecting: $inspecting,
            currency: .usd, indicators: indicators, snapSignal: snapSignal
          )
          .id(range)
        }
      }
      .frame(height: 286) // CandlestickChart.tsx:1875,1888 keeps the chart viewport during loading.
      // PerpDetailScreen.tsx:133-142 uses TimeframeSelector without the chart type toggle.
      TimeframeSelector(items: PerpsChartRange.allCases, selected: range,
                        label: { $0.label }, scrollable: true,
                        accent: perpsGreen, background: perpsBackground) { item in
        if range == item { snapSignal += 1 } else { resolutionValue = item.rawValue }
      }
      .padding(.top, 4) // Chart.tsx:157-186 uses a 20pt chart-to-selector gap.
    }.task(id: "\(symbol):\(range.rawValue):\(scenePhase == .active)") {
      candleGeneration = UUID()
      let selected = range
      let key = "\(symbol):\(selected.rawValue)"
      let cached = store.candleQuery.cached(key)
      candles = cached?.value ?? []
      loading = cached == nil
      error = nil
      historyLoading = false
      historyExhausted = false
      guard scenePhase == .active else { return }
      var firstFetch = true
      while !Task.isCancelled {
        let end = Int64(Date().timeIntervalSince1970 * 1000)
        let lastFetch = store.candleQuery.cached(key).map { Int64($0.fetchedAt.timeIntervalSince1970 * 1000) } ?? 0
        let lastTimestamp = max(candles.last?.t ?? 0, lastFetch)
        let interval = selected.seconds * 1000
        let count = candles.isEmpty ? Int64(200) : min(200, max(3, (end - lastTimestamp + interval - 1) / interval + 2))
        var delay = 2.0
        do {
          // RN candlestickStore.ts:65-76 shares the navigation prefetch with the chart query.
          let result = try await store.candleQuery.fetch(key, force: !firstFetch) {
            let result = try await self.store.candles(symbol: self.symbol, interval: selected.interval, startTime: end - interval * count, endTime: end)
            var merged = self.store.candleQuery.cached(key)?.value ?? []
            let sorted = result.sorted { $0.t < $1.t }
            if let first = sorted.first {
              let overlap = merged.firstIndex { $0.t >= first.t } ?? merged.endIndex
              merged.replaceSubrange(overlap..., with: sorted)
              if merged.count > 5000 { merged.removeFirst(merged.count - 5000) }
            }
            return merged
          }
          guard !Task.isCancelled else { return }
          let sorted = result.sorted { $0.t < $1.t }
          if let first = sorted.first {
            let overlap = candles.firstIndex { $0.t >= first.t } ?? candles.endIndex
            candles.replaceSubrange(overlap..., with: sorted)
            if candles.count > 5000 { candles.removeFirst(candles.count - 5000) }
          }
          store.candleQuery.set(candles, for: key)
          error = nil
        } catch {
          guard !Task.isCancelled else { return }
          if candles.isEmpty { self.error = error.localizedDescription }
          delay = 5
        }
        firstFetch = false
        loading = false
        do { try await Task.sleep(for: .seconds(delay)) } catch { return }
      }
    }
  }

  @MainActor private func loadHistory() async {
    guard !historyLoading, !historyExhausted, candles.count < 5000, let first = candles.first else { return }
    let selected = range
    let key = "\(symbol):\(selected.rawValue)"
    let generation = candleGeneration
    let count = min(500, 5000 - candles.count)
    historyLoading = true
    do {
      let older = try await store.candles(symbol: symbol, interval: selected.interval, startTime: first.t - selected.seconds * Int64(count) * 1000, endTime: first.t - 1)
      guard generation == candleGeneration else { return }
      let existing = Set(candles.map(\.t))
      let additions = older.filter { $0.t < first.t && !existing.contains($0.t) }
      historyExhausted = additions.count < count
      candles = Array((additions + candles).sorted { $0.t < $1.t }.suffix(5000))
      store.candleQuery.set(candles, for: key, fetchedAt: store.candleQuery.cached(key)?.fetchedAt ?? Date())
    } catch {
      if generation == candleGeneration { Log.warn("[perps] historical candles failed: \(error.localizedDescription)") }
    }
    if generation == candleGeneration { historyLoading = false }
  }
}

struct PerpsTradeDetailsSheet: View {
  let trade: PerpsTrade
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.panModalBottomInset) private var bottomInset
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
  private var entry: Decimal? { PerpsRules.entryPrice(fill) }
  var body: some View {
    GeometryReader { geometry in
      VStack(spacing: 0) {
        Spacer(minLength: 0)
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
        if !opening { RText(perpsFormatUSD(net), .heading44, weight: .heavy, color: net < 0 ? RColor.negative : RColor.positive) }
        VStack(spacing: 4) {
          stat(L.t("perps.trade_details_sheet.market"), fill.coin, highlighted: true)
          if opening { stat(L.t("perps.trade_details_sheet.entry_price"), perpsAssetPrice(fill.px)) }
          else {
            if let entry { stat(L.t("perps.trade_details_sheet.entry_price"), perpsAssetPrice(AmountFormatting.plainString(entry))) }
            stat(L.t("perps.trade_details_sheet.close_price"), perpsAssetPrice(fill.px), highlighted: true)
            Button { hidden.toggle() } label: { stat(L.t(net < 0 ? "perps.trade_details_sheet.loss" : "perps.trade_details_sheet.profit"), hidden ? "•••••" : perpsFormatUSD(net)) }.buttonStyle(.pressAnimation(scaleTo: 0.975))
          }
          stat(L.t("perps.trade_details_sheet.date"), tradeDate(fill.time), highlighted: true)
        }
      }.padding(.horizontal, 24).padding(.vertical, 36)
        }
        .frame(maxHeight: geometry.size.height * 0.85)
        .background(perpsBackground, in: RoundedRectangle(cornerRadius: 42))
        .overlay(alignment: .top) {
          Capsule().fill(RColor.labelQuaternary).frame(width: 36, height: 5)
            .frame(maxWidth: .infinity).frame(height: 32, alignment: .top)
            .padding(.top, 14).panModalDragRegion()
        }
        .padding(.horizontal, 8).padding(.bottom, max(8, bottomInset))
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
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
  @Environment(\.panModalBottomInset) private var bottomInset
  let iconURL: URL?
  var body: some View {
    VStack {
      Spacer()
      VStack(alignment: .leading, spacing: 20) {
        RainbowCoinIcon(icon: iconURL, symbol: symbol, size: 44)
        RText(name ?? symbol, .heading26)
        if let description { RText(description, .body17, weight: .medium, token: .labelTertiary) }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.vertical, 36)
        .background(perpsBackground, in: RoundedRectangle(cornerRadius: 42))
        .overlay(alignment: .top) {
          Capsule().fill(RColor.labelQuaternary).frame(width: 36, height: 5)
            .frame(maxWidth: .infinity).frame(height: 32, alignment: .top)
            .padding(.top, 14).panModalDragRegion()
        }
        .padding(.horizontal, 8).padding(.bottom, max(8, bottomInset))
    }
  }
}

struct PerpsExplainSheet: View {
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.panModalBottomInset) private var bottomInset
  @State private var step = 0
  private var subtitles: [String] {
    (1...3).map { L.t("perps.explain_sheet.steps.step_\($0).subtitle_parts.0") }
  }
  var body: some View {
    VStack {
      Spacer(minLength: 0)
      VStack(spacing: 24) {
        RText(L.t("perps.common.title"), .title20, weight: .black)
        GeometryReader { geometry in
          let width = geometry.size.width
          ZStack {
            if step == 0 {
              Image("PerpsExplainerOrb").resizable().scaledToFit()
                .frame(width: width, height: width - 28).offset(y: 32)
              LinearGradient(colors: [RColor.Perps.darkCard, RColor.Perps.darkCard.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(width: width, height: 100).offset(y: 32 - width / 2 + 50)
            } else if step == 1 {
              Image("PerpsExplainerLongShort").resizable().scaledToFit()
                .frame(width: width + 224, height: 320).offset(y: 36)
              LinearGradient(colors: [RColor.Perps.darkCard.opacity(0), RColor.Perps.darkCard], startPoint: .top, endPoint: .bottom)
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
        .background(RColor.Perps.darkCard, in: RoundedRectangle(cornerRadius: 42))
        .overlay(alignment: .top) {
          Capsule().fill(RColor.labelQuaternary).frame(width: 36, height: 5)
            .frame(maxWidth: .infinity).frame(height: 32, alignment: .top)
            .padding(.top, 9).panModalDragRegion()
        }
        .padding(.horizontal, 8).padding(.bottom, max(8, bottomInset))
    }.environment(\.colorScheme, .dark).rainbowColorMode(.dark)
  }
}

private func marketIcon(_ market: PerpsMarket, size: CGFloat) -> some View { PerpsTokenIcon(market: market, symbol: market.symbol, size: size) }
private var separator: some View { Rectangle().fill(RColor.separatorSecondary).frame(height: 1) }
private func pill(_ text: String) -> some View { RText(text, .sub15, weight: .heavy, token: .labelTertiary).padding(.horizontal, 6).frame(height: 24).background(perpsNeutralPill, in: RoundedRectangle(cornerRadius: 10)) }
private func sectionHeader<Icon: View>(_ title: String, expanded: Binding<Bool>, @ViewBuilder icon: () -> Icon) -> some View { Button { expanded.wrappedValue.toggle() } label: { HStack(spacing: 10) { icon(); RText(title, .title20, weight: .heavy); Spacer(); RText("􀆈", .body17, weight: .heavy, color: perpsGreen).frame(width: 24, height: 14).rotationEffect(.degrees(expanded.wrappedValue ? 0 : -90)) }.frame(height: 14) }.buttonStyle(.pressAnimation(scaleTo: 0.98)) } // CollapsibleSectionBase.tsx:90-98
private func stat(_ title: String, _ value: String, highlighted: Bool = false) -> some View { HStack { RText(title, .body17, weight: .semibold, token: .labelSecondary); Spacer(); RText(value, .body17, weight: .medium) }.padding(.horizontal, 10).frame(height: 36).background(highlighted ? perpsGreen.opacity(0.03) : .clear, in: RoundedRectangle(cornerRadius: 14)) }
private struct PerpsAnnotation: Decodable { let displayName: String?; let description: String? }
private func aboutStat(_ icon: String, _ title: String, _ value: String, highlighted: Bool = false, logo: String? = nil) -> some View {
  HStack(spacing: 12) {
    RText(icon, .sub15, weight: .medium, token: .labelSecondary).frame(width: 20)
    RText(title, .body17, weight: .semibold, token: .labelSecondary)
    Spacer()
    if let logo {
      if logo == "HyperliquidLogo" {
        Image(logo).renderingMode(.template).resizable().scaledToFit().foregroundStyle(RColor.Perps.logoMint).frame(width: 10, height: 10)
          .frame(width: 16, height: 16).background(RColor.Perps.logoBackground, in: RoundedRectangle(cornerRadius: 6))
          .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(RColor.Perps.logoBorder, lineWidth: 1))
      } else {
        Image(logo).resizable().scaledToFit().frame(width: 16, height: 16).clipShape(RoundedRectangle(cornerRadius: 5))
      }
    }
    RText(value, .body17, weight: .medium).lineLimit(1)
  }.padding(.leading, 10).padding(.trailing, 12).frame(height: 36)
    .background(highlighted ? perpsGreen.opacity(0.03) : .clear, in: RoundedRectangle(cornerRadius: 14))
    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(highlighted ? perpsGreen.opacity(0.02) : .clear, lineWidth: 5 / 3))
}
private let compactUSDFormatters: [NumberFormatter] = [false, true].map { grouped in
  let formatter = NumberFormatter()
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.numberStyle = .decimal
  formatter.usesGroupingSeparator = grouped
  formatter.minimumFractionDigits = grouped ? 2 : 0
  formatter.maximumFractionDigits = 2
  return formatter
}

private func compactUSD(_ value: Decimal) -> String {
  let magnitude = abs(value)
  let divisor: Decimal = magnitude >= 1_000_000_000_000 ? 1_000_000_000_000 : magnitude >= 1_000_000_000 ? 1_000_000_000 : magnitude >= 1_000_000 ? 1_000_000 : magnitude >= 1_000 ? 1_000 : 1
  let suffix = divisor == 1_000_000_000_000 ? "T" : divisor == 1_000_000_000 ? "B" : divisor == 1_000_000 ? "M" : divisor == 1_000 ? "K" : ""
  var scaled = magnitude / divisor
  var rounded = Decimal()
  NSDecimalRound(&rounded, &scaled, 2, .plain)
  let formatted = compactUSDFormatters[suffix.isEmpty ? 1 : 0].string(from: NSDecimalNumber(decimal: rounded)) ?? "0"
  return "\(value < 0 ? "-" : "")$\(formatted)\(suffix)"
}
private func percent(_ value: String) -> String { "\(AmountFormatting.plainString(perpsDecimal(value) * 100))%" }
private func tradeDate(_ time: Int64) -> String { Date(timeIntervalSince1970: Double(time) / 1000).formatted(.dateTime.month(.abbreviated).day().hour().minute()) }
