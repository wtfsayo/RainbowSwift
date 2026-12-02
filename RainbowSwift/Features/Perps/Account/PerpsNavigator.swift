// Port of src/features/perps/screens/PerpsNavigator.tsx
// Pager and footer: PerpsNavigator.tsx:37-65, PerpsNavigatorFooter.tsx:69-181.
import SwiftUI
@MainActor @Observable final class PerpsPollingState {
  var isNewPositionScreenActive = false
}
func perpsHasNoWalletAssets(_ assets: [WalletAsset]?) -> Bool {
  let threshold: Decimal
  switch NativeCurrency.selected.code {
  case "ETH": threshold = Decimal(5) / 1_000_000
  case "CNY": threshold = 1
  case "KRW": threshold = 100
  case "RUB", "INR", "JPY": threshold = 10
  case "TRY": threshold = 4
  case "NZD": threshold = Decimal(1) / 10
  case "ZAR": threshold = 2
  default: threshold = Decimal(5) / 100
  }
  return !(assets ?? []).contains { $0.nativeValue > threshold }
}

struct PerpsAddCashSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.panModalTopInset) private var topInset

  var body: some View {
    if let account = app.account {
      if router.isCashEnabled {
        CashFlowScreen(walletAddress: account.address, walletService: app.walletService,
                       signupEnabled: remoteConfig.bool("cash_signup_enabled"),
                       isHardwareWallet: account.ledgerDeviceID != nil, onClose: dismiss)
      } else {
        FiatOnRampSheet(walletAddress: account.address, onClose: dismiss, safeAreaTop: topInset)
      }
    }
  }
}


private struct PerpsDetailRoute: Identifiable {
  let symbol: String
  let market: PerpsMarket?
  var id: String { symbol }
}


struct PerpsNavigator: View {
  @Environment(AppModel.self) private var app
  let destination: AppRouter.PerpsDestination?
  var initialPosition: String? = nil
  @Environment(\.scenePhase) private var scenePhase
  @State private var initialDestination: AppRouter.PerpsDestination?
  @State private var store = PerpsStore.shared
  @State private var polling = PerpsPollingState()
  @State private var detail: PerpsDetailRoute?
  @State private var requestedPosition: String?
  @State private var didInitializeDestination = false


  private func isDestination(_ matches: @escaping (AppRouter.PerpsDestination) -> Bool) -> Binding<Bool> {
    Binding(get: { initialDestination.map(matches) ?? false }, set: { if !$0 { initialDestination = nil } })
  }

  var body: some View {
    PerpsPager(destination: destination, initialPosition: initialPosition, requestedPosition: $requestedPosition) { symbol, market in
      // RN navigation/prefetchRegistry.ts:18-20 warms the chart before opening detail.
      store.prefetchCandles(symbol: symbol)
      detail = PerpsDetailRoute(symbol: symbol, market: market)
    }
    .background(perpsBackground.ignoresSafeArea())
    .panModalSheet(item: $detail, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, background: perpsBackground, transitionDuration: 0.3, springDamping: 1) { route in
      PerpsDetailScreen(symbol: route.symbol, initialMarket: route.market) { symbol in
        detail = nil
        requestedPosition = symbol
      }
    }
    .panModalSheet(isPresented: isDestination { if case .deposit = $0 { true } else { false } }, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, background: perpsBackground, showsHandle: false, interactWithScrollView: false, transitionDuration: 0.3, springDamping: 1) { PerpsDepositScreen() }
    .panModalSheet(isPresented: isDestination { if case .withdrawal = $0 { true } else { false } }, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, background: perpsBackground, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { PerpsWithdrawalScreen() }
    .panModalSheet(isPresented: isDestination { if case .history = $0 { true } else { false } }, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, background: perpsBackground, transitionDuration: 0.3, springDamping: 1) { PerpsTradeHistoryScreen() }
    .panModalSheet(isPresented: isDestination { if case .explain = $0 { true } else { false } }, topOffset: 0, cornerRadius: 0, backdropOpacity: 0.8, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { PerpsExplainSheet() }
    .environment(store)
    .environment(polling)
    .onChange(of: polling.isNewPositionScreenActive, initial: true) { _, active in
      LiveTokenStore.shared.setPerpsFast(active)
    }
    .onDisappear { LiveTokenStore.shared.setPerpsFast(false) }
    .onAppear {
      guard !didInitializeDestination else { return }
      didInitializeDestination = true
      if case .market(let market) = destination {
        store.prefetchCandles(symbol: market.symbol)
        detail = PerpsDetailRoute(symbol: market.symbol, market: market)
      } else {
        initialDestination = destination
      }
    }
    .task(id: app.account?.address) {
      if let address = app.account?.address { await store.refresh(address: address) }
    }
    .task(id: scenePhase == .active ? (polling.isNewPositionScreenActive ? 2 : 5) : 0) {
      guard scenePhase == .active else { return }
      // RN liveTokensStore.ts:117-125: the new-position route uses the fast tier.
      await store.subscribeMidPrices(fast: polling.isNewPositionScreenActive)
    }
  }
}

struct PerpsAccountScreen: View {
  @Environment(PerpsStore.self) private var store
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.colorScheme) private var colorScheme
  @State private var showingExplain = false
  @State private var showingDeposit = false
  @State private var showingAddCash = false
  @State private var showingWithdrawal = false
  var onSearch: (Bool) -> Void
  var onOpenMarket: (String, PerpsMarket?) -> Void
  @State private var closePosition: PerpsClearinghouse.PositionEntry.Position?

  init(onSearch: @escaping (Bool) -> Void, onOpenMarket: @escaping (String, PerpsMarket?) -> Void) {
    self.onSearch = onSearch
    self.onOpenMarket = onOpenMarket
  }
  private let accent = perpsGreen

  private var positions: [PerpsClearinghouse.PositionEntry.Position] {
    store.accounts.values.flatMap(\.assetPositions).map(\.position).filter { (Double($0.szi) ?? 0) != 0 }
  }
  private var markets: [PerpsMarket] {
    store.markets.sorted { a, b in
      switch store.marketSortOrder {
      case .change:
        let ap = Double(a.context.prevDayPx) ?? 0, bp = Double(b.context.prevDayPx) ?? 0
        return (ap > 0 ? (Double(a.price) ?? 0) / ap : 0) > (bp > 0 ? (Double(b.price) ?? 0) / bp : 0)
      case .price: return (Double(a.price) ?? 0) > (Double(b.price) ?? 0)
      case .volume: return (Double(a.context.dayNtlVlm) ?? 0) > (Double(b.context.dayNtlVlm) ?? 0)
      }
    }
  }
  private var equity: Decimal {
    positions.reduce(.zero) { $0 + positionEquity($1) }
  }
  private var pnl: Decimal { positions.reduce(.zero) { $0 + (Decimal(string: $1.unrealizedPnl) ?? 0) } }
  private var hasNoWalletAssets: Bool { perpsHasNoWalletAssets(app.assetStore.userAssets) }
  // hyperliquidAccountStore.ts:54-62 treats missing account data as zero.
  private var availableBalance: Decimal { store.availableBalance ?? 0 }

  var body: some View {
    ZStack(alignment: .bottom) {
      ScrollView {
        VStack(spacing: 20) {
          balanceCard
          VStack(spacing: 24) {
            // PerpsAccountScreen.tsx:46-49 uses tertiary separators, not secondary.
            Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
            positionsSection
            Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
            marketsSection
          }
        }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 118).panModalContent()
          .contentShape(Rectangle())
      }
      .contentShape(Rectangle())
      Button {
        if availableBalance == 0 {
          if hasNoWalletAssets {
            if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) { showingAddCash = true }
          }
          else { showingDeposit = true }
        } else { onSearch(true) }
      } label: {
        let label = hasNoWalletAssets ? "perps.actions.fund_wallet" : availableBalance == 0 ? "perps.deposit.title" : "perps.actions.new_position"
        RText(L.t(label), .title20, weight: .black, color: colorScheme == .dark ? .black : .white).frame(maxWidth: .infinity).frame(height: 48).modifier(PerpsPrimaryFill())
      }
      .buttonStyle(.pressAnimation())
      .padding(.horizontal, 20)
      .padding(.top, 18)
      .padding(.bottom, max(TabBarMetrics.safeBottom, 20) + 4) // PerpsNavigatorFooter.tsx:362
      .background(colorScheme == .dark ? RColor.Perps.surfacePrimary : Color.white)
      .overlay(alignment: .top) {
        if colorScheme == .dark { accent.opacity(0.1).frame(height: 2) }
      }
    }.background(colorScheme == .dark ? RColor.Perps.navigationDark : RColor.Perps.navigationLight)
      .panModalSheet(isPresented: $showingExplain, topOffset: 0, cornerRadius: 0, backdropOpacity: 0.8, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { PerpsExplainSheet() }
      .panModalSheet(isPresented: Binding(get: { closePosition != nil }, set: { if !$0 { closePosition = nil } }), topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
        if let closePosition { VStack { Spacer(); PerpsClosePositionSheet(position: closePosition) } }
      }
      .watchingModeAlert(inSheet: true)
      .panModalSheet(isPresented: $showingAddCash, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { PerpsAddCashSheet() }
      .panModalSheet(isPresented: $showingDeposit, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, background: perpsBackground, showsHandle: false, interactWithScrollView: false, transitionDuration: 0.3, springDamping: 1) { PerpsDepositScreen() }
      .panModalSheet(isPresented: $showingWithdrawal, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, background: perpsBackground, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { PerpsWithdrawalScreen() }
  }

  private var balanceCard: some View {
    HStack(spacing: 12) {
      RainbowCoinIcon(icon: URL(string: "https://rainbowme-res.cloudinary.com/image/upload/v1668633498/assets/ethereum/0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48.png"), symbol: "USDC", size: 40)
      VStack(alignment: .leading, spacing: 10) {
        RText(L.t("perps.account.available_balance").uppercased(), .mini11, weight: .heavy, token: .labelSecondary).fixedSize(horizontal: true, vertical: false) // AccountBalanceCard.tsx:38-43
        RText(perpsFormatUSD(availableBalance), .body17, weight: .heavy, color: accent.opacity(availableBalance == 0 ? 0.4 : 1))
      }
      Spacer()
      let balance = availableBalance
        HStack(spacing: 10) {
          if balance > 0 {
            Button {
              if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) { showingWithdrawal = true }
            } label: {
              RText("\u{10017D}", .title20, weight: .black, color: accent)
                .frame(width: 52, height: 40)
                .background(accent.opacity(colorScheme == .dark ? 0.08 : 0.10), in: Capsule())
                .overlay(Capsule().strokeBorder(accent.opacity(colorScheme == .dark ? 0.06 : 0.03), lineWidth: 2))
            }.buttonStyle(.pressAnimation()).accessibilityLabel(L.t("perps.withdraw.title"))
          }
          Button {
            if balance == 0 && hasNoWalletAssets {
              if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) { showingAddCash = true }
            }
            else if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) { showingDeposit = true }
          } label: {
            if balance > 0 {
              RText("\u{10017C}", .title20, weight: .black, color: colorScheme == .dark ? .black : .white).frame(width: 52, height: 40).modifier(PerpsPrimaryFill())
            } else {
              RText(L.t(hasNoWalletAssets ? "perps.actions.fund_wallet" : "perps.deposit.title"), hasNoWalletAssets ? .body17 : .title20, weight: .black, color: colorScheme == .dark ? .black : .white).fixedSize(horizontal: true, vertical: false).padding(.horizontal, 16).frame(height: 40).modifier(PerpsPrimaryFill()) // AccountBalanceCard.tsx:96-113
            }
          }.buttonStyle(.pressAnimation()).accessibilityLabel(L.t(balance == 0 && hasNoWalletAssets ? "perps.actions.fund_wallet" : "perps.deposit.title"))
        }
    }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
      .background(RColor.Perps.surfacePrimary, in: Capsule())
      .overlay(Capsule().strokeBorder(colorScheme == .dark ? accent.opacity(0.06) : .clear, lineWidth: 2))
      .rainbowShadow(RShadow.s18)
  }

  private var positionsSection: some View {
    VStack(spacing: 24) {
      VStack(spacing: 16) {
        HStack {
          RText(L.t("perps.positions.open_positions"), .body17, weight: .heavy, resolvedColor: { [self] mode, contextAccent in positions.isEmpty ? RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
          Spacer()
          if !positions.isEmpty {
            let initialMargin = equity - pnl
            let percentage = initialMargin == 0 ? 0 : NSDecimalNumber(decimal: pnl / initialMargin * 100).doubleValue
            HStack(spacing: 2) {
              RText(pnl > 0 ? "􀄨" : "􀄩", RainbowType(size: 12, lineHeight: 12, tracking: 0, weight: .heavy), weight: .heavy, resolvedColor: { [self] mode, contextAccent in pnl > 0 ? RColor.positive : pnl < 0 ? RColor.negative : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
              RText(String(format: "%.2f%%", abs(percentage)), .body17, weight: .heavy, resolvedColor: { [self] mode, contextAccent in pnl > 0 ? RColor.positive : pnl < 0 ? RColor.negative : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
            }
          }
        }
        HStack {
          RText(perpsFormatUSD(equity), .heading30, weight: .heavy, resolvedColor: { [self] mode, contextAccent in positions.isEmpty ? RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) : RForeground.label.resolve(mode: mode, accent: contextAccent) })
          Spacer()
          if !positions.isEmpty {
            let pnlColor = pnl > 0 ? RColor.positive : pnl < 0 ? RColor.negative : RColor.labelTertiary
            HStack(spacing: 2) {
              RText(pnl > 0 ? "+" : "-", .title20, weight: .heavy, color: pnlColor)
                .shadow(color: colorScheme == .dark ? pnlColor.opacity(0.2) : .clear, radius: 16)
              RText(perpsFormatUSD(abs(pnl)), .heading22, weight: .heavy, color: pnlColor)
                .shadow(color: colorScheme == .dark ? pnlColor.opacity(0.2) : .clear, radius: 16)
            }
          }
        }
      }.padding(.horizontal, 4)
      if positions.isEmpty {
        VStack(spacing: 20) {
          Image("infinity").renderingMode(.template).foregroundStyle(accent)
          RText(L.t("perps.positions.no_open_positions"), .title20, weight: .heavy, token: .labelSecondary)
          Button { showingExplain = true } label: {
            HStack(spacing: 4) {
              RText(L.t("perps.positions.learn_more_about_perps"), .sub15, weight: .bold, token: .labelTertiary)
              RText("\u{10018A}", .mini11, weight: .heavy, token: .labelQuaternary)
            }
          }.buttonStyle(.pressAnimation())
        }.padding(.bottom, 24).frame(height: 124) // OpenPositionsSection.tsx:60-62 includes padding in the height.
      } else {
        VStack(spacing: 20) {
          ForEach(positions, id: \.coin) { position in
            Button { onOpenMarket(position.coin, store.markets.first { $0.symbol == position.coin }) } label: {
              positionCard(position)
            }.buttonStyle(.pressAnimation(scaleTo: 0.975))
              .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                closePosition = position
              })
          }
        }
      }
    }
  }

  private func positionEquity(_ position: PerpsClearinghouse.PositionEntry.Position) -> Decimal {
    PerpsRules.equity(position)
  }

  private func positionCard(_ position: PerpsClearinghouse.PositionEntry.Position) -> some View {
    let market = store.markets.first { $0.symbol == position.coin }
    let isLong = (Decimal(string: position.szi) ?? 0) > 0
    let sideColor = isLong ? RColor.positive : RColor.negative
    let pnl = Decimal(string: position.unrealizedPnl) ?? 0
    let surface = colorScheme == .dark ? RColor.Perps.neutralFill : RColor.Perps.lightCard
    return VStack(spacing: 12) {
      HStack(spacing: 12) {
        PerpsTokenIcon(market: market, symbol: position.coin, size: 40)
        VStack(spacing: 12) {
          HStack {
            RText(position.coin.components(separatedBy: ":").last ?? position.coin, .body17, weight: .bold)
            RText("􀯻", .caption13, weight: .bold, token: .labelTertiary)
            Spacer()
            RText(perpsFormatUSD(positionEquity(position)), .body17, weight: .bold)
          }
          HStack(spacing: 5) {
            RText("\(position.leverage.value)x", .mini11, weight: .heavy, color: colorScheme == .dark ? RColor.PredictionAccent.ethereum : RColor.labelTertiary)
              .padding(.horizontal, 5.5).frame(height: 18)
              .background(colorScheme == .dark ? RColor.Perps.neutralPill : RColor.Perps.lightPill, in: Capsule())
            // PositionSideBadge.tsx:35-37 renders the uppercase position side.
            RText(L.t(isLong ? "perps.position_side.long" : "perps.position_side.short").uppercased(), .mini11, weight: .heavy, color: sideColor)
              .padding(.horizontal, 6).frame(height: 18).background(sideColor.opacity(0.08), in: Capsule())
            Spacer()
            RText("\(pnl < 0 ? "-" : "+") \(perpsFormatUSD(abs(pnl)))", .sub15, weight: .bold, color: pnl < 0 ? RColor.negative : RColor.positive)
          }
        }
      }
      Rectangle().fill(RColor.separatorTertiary).frame(height: 1).padding(.horizontal, -6)
      HStack(alignment: .top) {
        positionPrice(L.t("perps.positions.entry"), value: position.entryPx.map(perpsAssetPrice) ?? L.t("perps.common.not_available"))
        Spacer()
        PerpsPositionMarkPrice(symbol: position.coin, fallback: market?.price)
        Spacer()
        positionPrice(L.t("perps.common.liq_price").uppercased(), value: position.liquidationPx.map(perpsAssetPrice) ?? L.t("perps.common.not_available"), trailing: true)
      }
    }
    .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 18)
    .frame(maxWidth: .infinity)
    .background(surface, in: RoundedRectangle(cornerRadius: 32))
    .overlay(RoundedRectangle(cornerRadius: 32).strokeBorder(colorScheme == .dark ? surface : .clear, lineWidth: 2))
    .rainbowShadow(colorScheme == .dark ? [] : RShadow.s18)
  }

  private func positionPrice(_ label: String, value: String, highlighted: Bool = false, trailing: Bool = false) -> some View {
    VStack(alignment: trailing ? .trailing : .leading, spacing: 10) {
      RText(label, .mini11, weight: .bold, token: .labelQuaternary)
      RText(value, .sub15, weight: highlighted ? .heavy : .bold, color: highlighted ? RColor.label : RColor.labelSecondary)
    }
  }

  private var marketsSection: some View {
    VStack(spacing: 14) {
      HStack {
        Button { onSearch(false) } label: {
          HStack(spacing: 8) { RText(L.t("perps.markets.title"), .heading22, weight: .heavy); RText("\u{10018A}", .body17, weight: .bold, token: .labelQuaternary) }
        }.buttonStyle(.pressAnimation())
        Spacer()
        Button { onSearch(false) } label: {
          RText("\u{1002AB}", RainbowType(size: 12, lineHeight: 12, tracking: 0, weight: .heavy), weight: .heavy, token: .labelTertiary).frame(width: 28, height: 28).rainbowBackground(.fillTertiary, in: Circle())
        }.buttonStyle(.pressAnimation())
        // MarketSortOrderDropdown.tsx:12-20; useMarketSortOrderLabels.ts:12-25.
        NativeContextMenu(title: "", primaryAction: true, actions: {
          PerpsMarketSortOrder.allCases.map { value in
            let icon = value == .volume ? "chart.bar.xaxis" : value == .change ? "chart.line.uptrend.xyaxis" : "dollarsign"
            return UIAction(title: L.t("perps.sort.by_\(value.rawValue)"), image: UIImage(systemName: icon),
                            state: store.marketSortOrder == value ? .on : .off) { _ in store.marketSortOrder = value }
          }
        }) {
          HStack(spacing: 5) { RText(L.t("perps.sort.by_\(store.marketSortOrder.rawValue)"), .sub15, weight: .heavy, token: .labelTertiary); RText("\u{10018F}", RainbowType(size: 12, lineHeight: 12, tracking: 0, weight: .bold), weight: .bold, token: .labelQuaternary) }
            .padding(.horizontal, 11).frame(height: 28).overlay(Capsule().strokeBorder(RColor.separatorSecondary, lineWidth: 2))
        }
      }.padding(.leading, 4)
      VStack(spacing: 0) {
        ForEach(Array(markets.prefix(8))) { market in
          Button { onOpenMarket(market.symbol, market) } label: {
            PerpsMarketRow(market: market)
          }.buttonStyle(.pressAnimation(scaleTo: 0.975))
        }
        Button { onSearch(false) } label: {
          RText(L.t("perps.markets.view_all"), .body17, weight: .bold, color: accent).frame(maxWidth: .infinity).padding(12).background(accent.opacity(0.03), in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(accent.opacity(0.06), lineWidth: 1))
        }.buttonStyle(.pressAnimation()).padding(.top, 12)
      }.padding(.bottom, 20)
    }
  }
}

private struct PerpsPositionMarkPrice: View {
  let symbol: String
  let fallback: String?
  @State private var liveTokens = LiveTokenStore.shared
  private var quote: LiveTokenStore.Quote? { liveTokens.quote(for: "\(symbol):\(PerpsDepositExecution.hypercoreChainID)") }
  private var livePrice: String? { quote?.midPrice ?? quote?.price }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      RText(L.t("perps.positions.mark_price"), .mini11, weight: .bold, token: .labelQuaternary)
      RText((livePrice ?? fallback).map(perpsAssetPrice) ?? "-", .sub15, weight: .heavy)
    }
    .liveTokenSubscription(tokenId: "\(symbol):\(PerpsDepositExecution.hypercoreChainID)", route: .perps)
  }
}
