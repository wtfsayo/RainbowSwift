// Port of src/features/polymarket/screens/polymarket-navigator/PolymarketNavigator.tsx
import SwiftUI

struct PolymarketNavigator: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  private let initialPage: AppRouter.PolymarketPage
  private let destination: AppRouter.PolymarketDestination?
  private let initialCategory: String?
  private let initialSportsScope: String?
  @State private var store = PolymarketBrowseStore()
  @State private var livePrices = PolymarketLivePrices()
  @State private var eventColors: [String: PolymarketThemeColor] = [:]
  @State private var visibleEventTokens: [String: [String]] = [:]
  @State private var wallet = PolymarketStore.sharedWallet
  @State private var positions = PolymarketBrowseStore.sharedPositions
  @State private var showingDeposit = false
  @State private var showingWithdrawal = false
  @State private var showingExplain = false
  @State private var page: Page = .browse
  @State private var hasConsumedInitialPage = false
  @State private var category = "trending"
  @State private var sportsScope = "live"
  @State private var searchText = ""
  @State private var selectedEvent: EventLink?
  @State private var selectedPosition: PolymarketPosition?
  @State private var showLostPositions = false

  init(page: AppRouter.PolymarketPage, destination: AppRouter.PolymarketDestination?, category: String?, sportsScope: String?) {
    initialPage = page
    self.destination = destination
    initialCategory = category
    initialSportsScope = sportsScope
  }

  private enum Page { case browse, portfolio, search }
  private struct EventLink: Identifiable {
    let id: String
    var event: PolymarketEvent? = nil
  }
  /// polymarket/constants.ts:96-212 CATEGORIES `color.dark` / `color.light`; PolymarketEventCategorySelector.tsx:88 picks by mode.
  private struct Category: Identifiable {
    let id: String
    let label: String
    let symbol: String
    let palette: RColor.ThemedColor
    func color(dark isDark: Bool) -> Color { palette.resolve(dark: isDark) }
  }
  private let categories: [Category] = [
    .init(id: "trending", label: "Trending", symbol: "\u{10066D}", palette: RColor.Polymarket.categories[0]),
    .init(id: "sports", label: "Sports", symbol: "\u{1015C9}", palette: RColor.Polymarket.categories[1]),
    .init(id: "politics", label: "Politics", symbol: "\u{100929}", palette: RColor.Polymarket.categories[2]),
    .init(id: "finance", label: "Finance", symbol: "\u{1013A2}", palette: RColor.Polymarket.categories[3]),
    .init(id: "crypto", label: "Crypto", symbol: "\u{10145E}", palette: RColor.Polymarket.categories[4]),
    .init(id: "geopolitics", label: "Geopolitics", symbol: "\u{100D72}", palette: RColor.Polymarket.categories[5]),
    .init(id: "earnings", label: "Earnings", symbol: "\u{100441}", palette: RColor.Polymarket.categories[6]),
    .init(id: "tech", label: "Tech", symbol: "\u{1004D7}", palette: RColor.Polymarket.categories[7]),
    .init(id: "pop-culture", label: "Culture", symbol: "\u{100AD4}", palette: RColor.Polymarket.categories[8]),
    .init(id: "world", label: "World", symbol: "\u{1001AA}", palette: RColor.Polymarket.categories[9]),
    .init(id: "economy", label: "Economy", symbol: "\u{10039C}", palette: RColor.Polymarket.categories[10]),
    .init(id: "elections", label: "Elections", symbol: "\u{101148}", palette: RColor.Polymarket.categories[11]),
    .init(id: "mention-markets", label: "Mentions", symbol: "\u{100FCB}", palette: RColor.Polymarket.categories[12])
  ]
  private let accent = RColor.Polymarket.navigatorAccent
  private var background: Color { colorScheme == .dark ? RColor.Polymarket.fundingBackgroundDark : RColor.surfaceSecondary }

  var body: some View {
    NavigationStack {
    VStack(spacing: 0) {
      // PolymarketSheetHandle.tsx:21-30 places the handle at the safe-area edge.
      Capsule().fill(RColor.labelQuaternary).frame(width: 36, height: 5).padding(.top, 3)
        .frame(maxWidth: .infinity).panModalDragRegion()
      navbar.panModalDragRegion()
      TabView(selection: $page) {
        VStack(spacing: 0) {
          categorySelector
          if category == "sports" { SportsScreen(initialScope: sportsScope, predictionsHost: true).id(sportsScope) }
          else { eventList(store.events, loadMore: { await store.loadMore() }) }
        }.tag(Page.browse)
        portfolio.tag(Page.portfolio)
        Group {
          if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            emptyMessage(L.t("predictions.search.placeholder"))
          } else if store.searchEvents.isEmpty && !store.searchLoading {
            emptyMessage(L.t("predictions.search.no_results"))
          } else {
            eventList(store.searchEvents, loadMore: { await store.searchMore() })
          }
        }.tag(Page.search)
      }.tabViewStyle(.page(indexDisplayMode: .never)).frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) { footer }
    }
    .background(background.ignoresSafeArea())
    .onAppear {
      guard !hasConsumedInitialPage else { return }
      hasConsumedInitialPage = true
      switch initialPage {
      case .browse: page = .browse
      case .portfolio: page = .portfolio
      case .search: page = .search
      }
      switch destination {
      case .deposit: showingDeposit = true
      case .withdrawal: showingWithdrawal = true
      case .event(let id): PolymarketStore.prefetchEvent(id); selectedEvent = EventLink(id: id)
      case .explain: showingExplain = true
      case nil: break
      }
    }
    .task {
      if let requested = initialCategory, categories.contains(where: { $0.id == requested }) {
        category = requested
      }
      sportsScope = initialSportsScope ?? "live"
      await store.selectCategory(category)
    }
    .task(id: "\(visibleEventTokens.values.flatMap { $0 }.sorted().joined(separator: ",")):\(scenePhase):\(page)") {
      guard scenePhase == .active && page != .portfolio else { return }
      await livePrices.poll(tokenIDs: visibleEventTokens.values.flatMap { $0 }, interval: .seconds(5), includeBuy: false)
    }
    .modifier(PolymarketHostLifecycle(wallet: wallet, positions: positions, active: true, pollPrices: page == .portfolio))
    .panModalSheet(isPresented: $showingDeposit, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, showsHandle: false, interactWithScrollView: false, transitionDuration: 0.3, springDamping: 1) {
      PolymarketDepositScreen(refreshBalance: { await refreshBalance() })
    }
    .panModalSheet(isPresented: $showingWithdrawal, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      PolymarketWithdrawalScreen(refreshBalance: { proxy in await wallet.refreshWithdrawalBalance(proxyAddress: proxy) })
    }
    .panModalSheet(isPresented: $showingExplain, topOffset: 0, cornerRadius: 0, backdropOpacity: 0.8, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { PolymarketExplainSheet() }
    .panModalSheet(item: $selectedPosition, onDismiss: {
      Task {
        await positions.loadPositions(address: wallet.walletAddress)
        await refreshBalance()
      }
    }, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { position in
      if position.redeemable {
        PolymarketRedeemPositionSheet(position: position)
      } else {
        PolymarketSellPositionSheet(position: position)
      }
    }
    .task(id: searchText) {
      guard page == .search else { return }
      // RN PolymarketSearchFooter.tsx:41-46 debounces search by 500 ms.
      do { try await Task.sleep(nanoseconds: 500_000_000) } catch { return }
      await store.search(searchText)
    }
    .panModalSheet(item: $selectedEvent, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, background: background, showsHandle: true, transitionDuration: 0.3, springDamping: 1) { link in
      PolymarketEventScreen(eventId: link.id, initialEvent: link.event)
    }
    }
    // Routes.ios.tsx:340 and navigation/config.tsx:620-630 present this stack at the top of the screen.
    .ignoresSafeArea(.container, edges: .top)
  }

  private var navbar: some View {
    // PolymarketNavbar.tsx:20-37 uses the account image and a centered title, with no close button.
    HStack {
      if let account = app.account {
        Text(account.emoji).font(.system(size: 20)).frame(width: 36, height: 36)
          .background(account.accentColor, in: Circle())
          .accessibilityLabel(account.displayName)
      }
      Spacer()
    }
    .frame(maxWidth: .infinity, minHeight: 60)
    .overlay {
      HStack(spacing: 12) {
        RText("\u{100AF8}", .body17, weight: .bold, color: accent)
        RText(L.t("predictions.navbar.title"), .title20, weight: .heavy)
      }
    }
    .padding(.horizontal, 20)
  }

  private var categorySelector: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 2) {
        ForEach(categories) { item in
          Button {
            category = item.id
            Task { await store.selectCategory(item.id) }
          } label: {
            HStack(spacing: 6) {
              RText(item.symbol, RainbowType(size: 16, lineHeight: 16, tracking: 0, weight: .heavy), weight: .heavy, color: category == item.id || colorScheme != .dark ? item.color(dark: colorScheme == .dark) : RColor.label)
                .frame(width: 24, height: 20)
              // PolymarketEventCategorySelector.tsx:131-145 uses 17pt heavy label color in every state.
              RText(item.label, .body17, weight: .heavy, token: .label)
            }
            .padding(.leading, 10).padding(.trailing, 16).frame(height: 40)
            .background {
              if category == item.id {
                Capsule().fill(item.color(dark: colorScheme == .dark).opacity(0.06)
                  .shadow(.inner(color: item.color(dark: colorScheme == .dark).opacity(colorScheme == .dark ? 0.28 : 0), radius: 16, y: 8)))
              }
            }
            .overlay(Capsule().strokeBorder(category == item.id ? item.color(dark: colorScheme == .dark).opacity(0.06) : .clear, lineWidth: 2))
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }.padding(.horizontal, 16)
    }.frame(height: 40)
  }

  private func eventList(_ events: [PolymarketEvent], loadMore: @escaping () async -> Void) -> some View {
    ScrollView {
      LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
        // PolymarketEventsListBase.tsx:58-60,83-90 shows six skeleton cards whenever the list is empty, including errors.
        if events.isEmpty {
          ForEach(0..<6, id: \.self) { _ in
            RoundedRectangle(cornerRadius: 26, style: .continuous)
              .fill(colorScheme == .dark ? RBackground.fillQuaternary.resolve(mode: .dark, accent: nil).color : RColor.fillSecondary)
              .frame(height: 224)
          }
        }
        ForEach(events) { event in
          // PolymarketEventsListItem.tsx:268 passes the selected event to the event screen.
          Button { PolymarketStore.prefetchEvent(event.id); selectedEvent = EventLink(id: event.id, event: event) } label: { eventCard(event) }
            .task(id: event.id) {
              guard eventColors[event.id] == nil else { return }
              if let color = await PolymarketRedeemImageColor.card(url: (event.image ?? event.icon).flatMap(URL.init(string:))) {
                eventColors[event.id] = color
              }
            }
            .buttonStyle(.pressAnimation(scaleTo: 0.96))
            .onAppear { visibleEventTokens[event.id] = eventOutcomes(event).compactMap { $0.2 } }
            .onDisappear { visibleEventTokens.removeValue(forKey: event.id) }
            .task { if event.id == events.last?.id { await loadMore() } }
        }
      }
      // PolymarketEventsListBase.tsx:44-53,122-130 adds a 6pt wrapper margin
      // above skeletons and keeps footer clearance inside the scroll content.
      .padding(.horizontal, 12).padding(.top, events.isEmpty ? 18 : 12).padding(.bottom, 114).panModalContent()
    }
  }

  private func eventCard(_ event: PolymarketEvent) -> some View {
    let outcomes = eventOutcomes(event)
    let accent = (eventColors[event.id] ?? PolymarketTeamColors.colorBySeed(event.id)).color(isDark: colorScheme == .dark)
    return VStack(alignment: .leading, spacing: 0) {
      AsyncImage(url: (event.icon ?? event.image).flatMap(URL.init(string:))) { image in image.resizable().scaledToFill() } placeholder: { RColor.fill }
        .frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 9)).padding(.bottom, 16)
      RText(event.title, .body17, weight: .heavy, numberOfLines: outcomes.count > 1 ? 3 : 4)
        .frame(maxWidth: .infinity, alignment: .leading)
      Spacer(minLength: 4)
      VStack(spacing: 0) {
        ForEach(Array(outcomes.enumerated()), id: \.offset) { index, outcome in
          if index > 0 { Rectangle().fill(accent.opacity(0.03)).frame(height: 1).padding(.leading, 10).padding(.trailing, 16) }
          HStack(spacing: 5) {
            RText(outcome.2.flatMap { livePrices.sell[$0] }.map { "\(($0 * 100).formatted(.number.precision(.fractionLength(0))))%" } ?? outcome.0, .caption13, weight: .heavy, color: accent)
            RText(outcome.1, .caption13, weight: index == 0 ? .heavy : .bold, resolvedColor: { [self] mode, contextAccent in index == 0 ? RForeground.label.resolve(mode: mode, accent: contextAccent) : RForeground.labelSecondary.resolve(mode: mode, accent: contextAccent) }, numberOfLines: 1)
            Spacer(minLength: 0)
          }.padding(.horizontal, 12).frame(height: 32)
        }
      }.background(
        LinearGradient(gradient: Gradient(stops: [.init(color: accent.reinterpretedAsSRGB().opacity(0.14), location: 0.06), .init(color: .clear, location: 1)]), startPoint: UnitPoint(x: -0.06, y: 0), endPoint: UnitPoint(x: 0.76, y: 0)),
        in: RoundedRectangle(cornerRadius: 14)
      )
      .overlay(RoundedRectangle(cornerRadius: 14).stroke(
        LinearGradient(colors: [accent.reinterpretedAsSRGB().opacity(0.16), .clear], startPoint: UnitPoint(x: -1, y: 0), endPoint: UnitPoint(x: 0.8, y: 0)), lineWidth: 2))
        .padding(.leading, -8).padding(.trailing, -16)
    }
    .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 12)
    .frame(maxWidth: .infinity, minHeight: 224, maxHeight: 224, alignment: .topLeading)
    .background(
      colorScheme == .dark
        ? AnyShapeStyle(LinearGradient(colors: [accent.reinterpretedAsSRGB().opacity(0.24), .clear], startPoint: UnitPoint(x: -0.08, y: -0.08), endPoint: UnitPoint(x: 0.64, y: 0.68)))
        : AnyShapeStyle(RColor.Polymarket.white89),
      in: RoundedRectangle(cornerRadius: 26)
    )
    .overlay(RoundedRectangle(cornerRadius: 26).stroke(
      LinearGradient(colors: colorScheme == .dark ? [accent.reinterpretedAsSRGB().opacity(0.16), .clear] : [.white, .white], startPoint: UnitPoint(x: -0.08, y: -0.08), endPoint: UnitPoint(x: 0.64, y: 0.68)), lineWidth: 2))
  }

  private func eventOutcomes(_ event: PolymarketEvent) -> [(String, String, String?)] {
    let markets = (event.markets ?? []).filter { market in
      let resolution = market.version == "v2" ? market.resolutionStatus : ((market.version == nil || market.version == "v1") && market.umaResolutionStatus == "resolved" ? "resolved" : nil)
      return market.active != false && market.closed != true && resolution != "resolved" && resolution != "inactive"
    }
    guard let first = markets.first else { return [("", L.t("predictions.outcomes.yes"), nil)] }
    if markets.count == 1 || (first.sportsMarketType == "moneyline" && first.outcomeNames.first != "Yes") {
      return Array(first.outcomeNames.prefix(2).enumerated()).map { index, name in
        let price = index < first.prices.count ? Double(first.prices[index]) ?? 0 : 0
        return ("\(Int((price * 100).rounded()))%", name, index < first.tokenIDs.count ? first.tokenIDs[index] : nil)
      }
    }
    let filtered = [0.05, 0.01].map { threshold in markets.filter { ($0.lastTradePrice ?? 0) >= threshold } }.first { $0.count >= 2 } ?? markets
    return filtered.prefix(2).map { market in
      let price = market.lastTradePrice ?? ((market.bestAsk != nil && market.bestBid != nil) ? ((market.bestAsk! + market.bestBid!) / 2) : 0)
      return ("\(Int((price * 100).rounded()))%", market.groupItemTitle ?? market.outcomeNames.first ?? L.t("predictions.outcomes.yes"), market.tokenIDs.first)
    }
  }

  private var portfolio: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        balanceCard
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
        VStack(alignment: .leading, spacing: 16) {
          RText(L.t("perps.positions.open_positions"), .body17, weight: .heavy, resolvedColor: { [self] mode, contextAccent in positions.positions.isEmpty ? RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
          if positions.positionsLoading { ProgressView() }
          else if positions.positionsError == nil {
            RText(positions.positionsSummary(prices: positions.positionPrices.buy).value.formatted(.currency(code: "USD")), .heading30, weight: .heavy, resolvedColor: { [self] mode, contextAccent in positions.positions.isEmpty ? RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) : RForeground.label.resolve(mode: mode, accent: contextAccent) })
          }
          if positions.positionsError != nil {
            RText(L.t("predictions.errors.failed_to_load"), .body17, weight: .bold, token: .labelSecondary)
            Button(L.t("sports.retry")) { Task { await positions.loadPositions(address: wallet.walletAddress) } }.foregroundStyle(accent)
          } else if !positions.positionsLoading && positions.positions.isEmpty {
            VStack(spacing: 20) {
              RText("\u{100AF8}", RainbowType(size: 34, lineHeight: 34, tracking: 0, weight: .heavy), weight: .heavy, color: accent)
              RText(L.t("predictions.position.no_open_positions"), .title20, weight: .heavy, token: .labelSecondary)
            }.frame(maxWidth: .infinity).frame(height: 124)
          } else {
            let active = positions.positions.filter { !$0.redeemable || $0.currentValue != 0 }
              .sorted {
                if $0.redeemable != $1.redeemable { return !$0.redeemable }
                return $0.currentValue > $1.currentValue
              }
            let lost = positions.positions.filter { $0.redeemable && $0.currentValue == 0 }
            ForEach(active) { position in positionRow(position) }
            if !lost.isEmpty {
              Button {
                showLostPositions.toggle()
              } label: {
                RText(L.t(showLostPositions ? "predictions.account.hide_lost_bets" : "predictions.account.show_lost_bets"), .body17, weight: .bold)
                  .frame(maxWidth: .infinity).frame(height: 44)
              }
              if showLostPositions {
                RText(L.t("predictions.account.lost_bets_dont_clear"), .sub15, weight: .semibold, token: .labelTertiary, align: .center)
                ForEach(lost) { position in positionRow(position) }
              }
            }
          }
        }.padding(.horizontal, 8)
      }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 102).panModalContent()
    }.refreshable {
      async let refreshedPositions: Void = positions.loadPositions(address: wallet.walletAddress)
      async let balance: Void = refreshBalance()
      _ = await (refreshedPositions, balance)
    }
  }

  private func positionRow(_ position: PolymarketPosition) -> some View {
    PolymarketPositionRow(position: position,
                          onOpen: { PolymarketStore.prefetchEvent(position.eventId); selectedEvent = EventLink(id: position.eventId) },
                          onAction: { selectedPosition = position })
  }


  // PolymarketAccountBalanceCard.tsx:20–115.
  private var balanceCard: some View {
    let balance = wallet.collateralBalance
    let isZero = balance == 0
    let hasNoAssets = app.assetStore.userAssets?.isEmpty == true
    return HStack(spacing: 12) {
      AsyncImage(url: URL(string: "https://rainbowme-res.cloudinary.com/image/upload/v1668633498/assets/ethereum/0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48.png")) { image in
        image.resizable().scaledToFit()
      } placeholder: { Circle().fill(RColor.fillSecondary) }
      .frame(width: 40, height: 40)
      VStack(alignment: .leading, spacing: 10) {
        RText(L.t("perps.account.available_balance").uppercased(), .mini11, weight: .heavy, token: .labelSecondary)
        if let balance {
          RText(balance.formatted(.currency(code: "USD")), .body17, weight: .heavy)
            .opacity(isZero ? 0.4 : 1)
            .shadow(color: RColor.Polymarket.fundingAccent.opacity(0.24), radius: 8)
        } else {
          ProgressView()
        }
      }
      Spacer(minLength: 0)
      if let balance {
        if balance > 0 {
          Button {
            if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) { showingWithdrawal = true }
          } label: {
            RText("\u{10017D}", .title20, weight: .black, color: accent)
              .foregroundStyle(accent).frame(width: 52, height: 40)
              .background(accent.opacity(colorScheme == .dark ? 0.08 : 0.1), in: Capsule())
              .overlay(Capsule().stroke(accent.opacity(colorScheme == .dark ? 0.06 : 0.03), lineWidth: 2))
          }.buttonStyle(.pressAnimation()).accessibilityLabel(L.t("perps.withdraw.title"))
        }
        Button {
          if isZero && hasNoAssets {
            router.presentBuy()
          } else if router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) {
            showingDeposit = true
          }
        } label: {
          Group {
            if balance > 0 {
              RText("\u{10017C}", .title20, weight: .black, color: colorScheme == .dark ? .black : .white).frame(width: 52)
            } else {
              RText(L.t(hasNoAssets ? "perps.actions.fund_wallet" : "perps.deposit.title"),
                    hasNoAssets ? .body17 : .title20, weight: .black, color: colorScheme == .dark ? .black : .white)
                .padding(.horizontal, 16)
            }
          }
          .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
          .frame(height: 40)
          .background(RColor.Polymarket.categories[0].resolve(dark: colorScheme == .dark), in: Capsule())
        }.buttonStyle(.pressAnimation()).accessibilityLabel(L.t("perps.deposit.title"))
      }
    }
    .padding(12).frame(height: 64)
    .background(colorScheme == .dark ? RColor.Polymarket.navigatorBalanceDark : Color.white, in: Capsule())
    .overlay(Capsule().stroke(colorScheme == .dark ? RColor.Polymarket.fundingAccent.opacity(0.16) : .clear, lineWidth: 2))
  }

  @MainActor private func refreshBalance() async {
    guard let address = app.account?.address else { wallet.clearWallet(); return }
    await wallet.loadWallet(owner: address)
  }

  private func emptyMessage(_ text: String) -> some View {
    VStack { RText(text, .body17, weight: .bold, token: .labelSecondary, align: .center).padding(.top, 100); Spacer() }.frame(maxWidth: .infinity)
  }

  private var footer: some View {
    HStack(spacing: 10) {
      if page == .search {
        RText("\u{1002AB}", .body17, weight: .heavy, color: accent)
        TextField(L.t("predictions.search.input_placeholder"), text: $searchText).font(.custom(RainbowWeight.bold.rawValue, size: 17)).submitLabel(.search).autocorrectionDisabled()
        Button(L.t("sports.cancel")) { searchText = ""; selectPage(.browse) }.foregroundStyle(accent).frame(height: 52)
      } else {
        HStack(spacing: 0) {
          tab(L.t("predictions.tabs.browse"), symbol: "\u{100AF8}", selected: page == .browse) { selectPage(.browse) }
          tab(L.t("predictions.tabs.portfolio"), symbol: "\u{1013A2}", selected: page == .portfolio) { selectPage(.portfolio) }
        }.padding(6).background { footerSurface.clipShape(Capsule()) }
        Spacer(minLength: 0)
        Button { selectPage(.search) } label: { RText("\u{1002AB}", RainbowType(size: 21, lineHeight: 21, tracking: 0, weight: .heavy), weight: .heavy, color: colorScheme == .dark ? accent : RColor.label).frame(width: 58, height: 58).background { footerSurface.clipShape(Circle()) } }
          .accessibilityLabel(L.t("sports.search"))
      }
    }.padding(.horizontal, 16).padding(.vertical, 8)
  }

  // PolymarketTabSelector.tsx:101-129 uses a blurred rail.
  private var footerSurface: some View {
    ZStack {
      background
      RainbowBlurView(style: colorScheme == .dark ? .dark : .light, intensity: 24)
    }
  }

  private func selectPage(_ next: Page) {
    // PolymarketNavigator.tsx:52-59 snappyMediumSpringConfig
    withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 500, damping: 70)) {
      page = next
    }
  }

  private func tab(_ label: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      // PolymarketTabSelector.tsx:46-49,192-233,245-257
      VStack(spacing: 2) {
        Text(symbol).font(.custom(RainbowWeight.heavy.rawValue, size: symbol == "\u{100AF8}" ? 21 : 20))
          .foregroundStyle(selected ? accent : RColor.label).frame(height: 22)
        Text(label).font(.custom(RainbowWeight.bold.rawValue, size: 13))
          .foregroundStyle(selected && colorScheme == .light ? accent : RColor.label).frame(height: 15)
      }
      .frame(width: 106, height: 54)
      .background(selected ? (colorScheme == .dark ? RColor.Polymarket.navigatorSelectionDark : RColor.Polymarket.navigatorSelectionLight) : Color.clear, in: Capsule())
      .overlay(Capsule().strokeBorder(selected ? RColor.Polymarket.navigatorSelectionBorder : .clear, lineWidth: 2))
    }.buttonStyle(.pressAnimation(scaleTo: 0.96))
  }
}

struct PolymarketPositionRow: View {
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @State private var livePrices = PolymarketLivePrices()
  @State private var eventColor: PolymarketThemeColor?
  let position: PolymarketPosition
  var showEventTitle = true
  var onOpen: (() -> Void)?
  let onAction: () -> Void

  private var action: String {
    if !position.redeemable { return L.t("predictions.position.cash_out") }
    return L.t(position.currentSize == position.currentValue ? "predictions.position.claim" : "predictions.position.clear")
  }

  private var accent: Color {
    let eventColor = eventColor ?? PolymarketTeamColors.colorBySeed(position.event?.id ?? position.eventId)
    let marketColor = position.market.map { PolymarketTeamColors.marketColors(market: $0, eventColor: eventColor).color } ?? eventColor
    return PolymarketTeamColors.positionColors(outcome: position.outcome, outcomeIndex: position.outcomeIndex ?? 0, teams: position.teams, marketColor: marketColor)
      .color(isDark: colorScheme == .dark)
  }

  var body: some View {
    VStack(spacing: 12) {
      if let onOpen {
        Button(action: onOpen) { positionDetails }
          .buttonStyle(.pressAnimation(scaleTo: 0.975))
      } else {
        positionDetails
      }
      Button(action: onAction) {
        RText(action, .body17, weight: .heavy, color: .white)
          .frame(maxWidth: .infinity).frame(height: 40)
          .background(colorScheme == .dark ? accent.opacity(0.42) : accent, in: Capsule())
          .overlay(Capsule().stroke(RColor.Polymarket.white08, lineWidth: 2))
      }.buttonStyle(.pressAnimation(scaleTo: 0.975))
    }.padding(12)
      .background(LinearGradient(colors: colorScheme == .dark ? [accent.reinterpretedAsSRGB().opacity(0.14), .clear] : [RColor.Polymarket.white80, .clear], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 24))
      .overlay(RoundedRectangle(cornerRadius: 24).stroke(LinearGradient(colors: colorScheme == .dark ? [accent.reinterpretedAsSRGB().opacity(0.06), .clear] : [.white, .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1))
      .task(id: "\(position.tokenId):\(scenePhase)") {
        guard scenePhase == .active else { return }
        await livePrices.poll(tokenIDs: [position.tokenId], interval: .seconds(5))
      }
      .task(id: position.eventId) {
        eventColor = await PolymarketRedeemImageColor.card(url: (position.event?.image ?? position.event?.icon).flatMap(URL.init(string:)))
      }
  }

  private var positionDetails: some View {
    let rawPrice = livePrices.buy[position.tokenId] ?? position.currentPrice ?? 0
    let tick = position.market?.orderPriceMinTickSize ?? 0.01
    let price = tick > 0 && tick.isFinite ? ceil(rawPrice / tick) * tick : rawPrice
    let value = position.redeemable ? position.currentValue : position.currentSize * price
    let cost = position.entryCostUSDC ?? (position.currentValue - position.unrealizedPnl)
    let pnl = value - cost
    let odds = livePrices.sell[position.tokenId] ?? position.currentPrice ?? 0
    return VStack(alignment: .leading, spacing: 14) {
      if showEventTitle, let event = position.event {
        HStack(spacing: 7) {
          AsyncImage(url: event.icon.flatMap(URL.init(string:))) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
            .frame(width: 16, height: 16).clipShape(RoundedRectangle(cornerRadius: 4))
          RText(event.title, .sub15, weight: .bold, token: .labelSecondary, numberOfLines: 1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.leading, 8).padding(.vertical, 6)
          .background(LinearGradient(colors: colorScheme == .dark ? [accent.reinterpretedAsSRGB().opacity(0.06), .clear] : [RColor.Polymarket.positionGradient.reinterpretedAsSRGB().opacity(0.6), .clear], startPoint: UnitPoint(x: 0.29, y: 0), endPoint: UnitPoint(x: 0.95, y: 0)), in: RoundedRectangle(cornerRadius: 12))
          .overlay(RoundedRectangle(cornerRadius: 12).stroke(LinearGradient(colors: colorScheme == .dark ? [accent.reinterpretedAsSRGB().opacity(0.04), .clear] : [RColor.Polymarket.positionGradient.reinterpretedAsSRGB(), .clear], startPoint: .leading, endPoint: UnitPoint(x: 0.75, y: 0)), lineWidth: 1))
      }
      HStack {
        RText(L.t("predictions.position.outcome"), .sub15, weight: .semibold, token: .labelQuaternary)
        Spacer()
        if position.redeemable {
          RText(L.t(position.currentSize == position.currentValue ? "predictions.position.won_badge" : "predictions.position.lost_badge"), .sub15, weight: .heavy, color: .white)
            .padding(.horizontal, 8).frame(height: 26)
            .background(position.currentSize == position.currentValue ? (colorScheme == .dark ? RColor.Polymarket.wonDark : RColor.positive) : (colorScheme == .dark ? RColor.Polymarket.lostDark : RColor.negative), in: Capsule())
            .overlay(Capsule().stroke(colorScheme == .dark ? RColor.Polymarket.white12 : RColor.Polymarket.black12, lineWidth: colorScheme == .dark ? 2 : 2 / 3))
        } else {
          RText(value.formatted(.currency(code: "USD")), .body17, weight: .bold)
        }
      }
      HStack(spacing: 6) {
        if let marketIcon = position.market?.icon, marketIcon != (position.event?.icon ?? marketIcon) {
          AsyncImage(url: position.icon.flatMap(URL.init(string:))) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
            .frame(width: 16, height: 16).clipShape(RoundedRectangle(cornerRadius: 4))
        }
        if position.redeemable {
          Image(systemName: position.currentSize == position.currentValue ? "checkmark.circle.fill" : "xmark.circle.fill")
            .font(.system(size: 16)).foregroundStyle(position.currentSize == position.currentValue ? RColor.positive : RColor.negative)
        }
        RText(positionOutcomeTitle, .body17, weight: .bold, numberOfLines: 1)
        if position.market?.groupItemTitle != nil { outcomeBadge }
        Spacer()
        if !position.redeemable {
          RText(pnl.formatted(.currency(code: "USD")), .sub15, weight: .bold, color: pnl > 0 ? RColor.positive : RColor.negative)
        }
      }
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
      HStack {
        metric(L.t("predictions.position.odds"), "\((odds * 100).formatted(.number.precision(.fractionLength(0...2))))%")
        Spacer()
        metric(L.t("predictions.position.bet"), polymarketCompactUSD(cost, decimals: 2))
        Spacer()
        metric(L.t(position.redeemable && position.currentSize == position.currentValue ? "predictions.position.won" : "predictions.position.to_win"), polymarketCompactUSD(position.currentSize, decimals: 2))
      }
    }.contentShape(Rectangle())
  }

  private var outcomeBadge: some View {
    let binary = ["yes", "no", "over", "under"].contains(position.outcome.lowercased())
    let color: Color = binary ? ((position.outcomeIndex ?? 0) == 0 ? (colorScheme == .dark ? Color.green50 : Color.green60) : (colorScheme == .dark ? RColor.Polymarket.outcomeRedDark : Color.red50)) : accent
    return RText(position.outcome.uppercased(), RainbowType(size: 11, lineHeight: 11, tracking: 0, weight: .heavy), weight: .heavy, color: color)
      .padding(.horizontal, 6).frame(height: 18)
      .background(color.opacity(0.12), in: Capsule())
      .overlay(Capsule().stroke(color.opacity(0.08), lineWidth: 1))
      .shadow(color: color.opacity(0.24), radius: 12)
  }

  private var positionOutcomeTitle: String {
    guard let market = position.market else { return position.outcome }
    if let line = market.line, line != 0 {
      if line > 0 { return "\(position.outcome) \(line.formatted())" }
      return "\(position.outcome) \((position.outcomeIndex ?? 0) == 0 ? "-" : "+")\(abs(line).formatted())"
    }
    return market.groupItemTitle ?? position.outcome
  }

  private func metric(_ title: String, _ value: String) -> some View {
    HStack(spacing: 3) {
      RText(title, .sub15, weight: .bold, token: .labelQuaternary)
      RText(value, .sub15, weight: .bold, token: .labelSecondary)
    }
  }
}

struct PolymarketHostLifecycle: ViewModifier {
  @Environment(AppModel.self) private var app
  @Environment(\.scenePhase) private var scenePhase
  let wallet: PolymarketStore
  let positions: PolymarketBrowseStore
  let active: Bool
  let pollPrices: Bool

  func body(content: Content) -> some View {
    let tokens = positions.positions.filter { !$0.redeemable }.map(\.tokenId).sorted()
    content
      .task(id: app.account?.address) {
        guard active else { return }
        guard let address = app.account?.address else { wallet.clearWallet(); return }
        await wallet.loadWallet(owner: address)
      }
      .task(id: wallet.walletAddress) {
        guard active else { return }
        await positions.loadPositions(address: wallet.walletAddress)
      }
      .task(id: "\(tokens.joined(separator: ",")):\(scenePhase):\(pollPrices)") {
        guard active, pollPrices, scenePhase == .active else { return }
        await positions.positionPrices.poll(tokenIDs: tokens, interval: .seconds(5))
      }
      .onReceive(PolymarketPositionRefresh.publisher) { proxy in
        guard active, wallet.walletAddress?.caseInsensitiveCompare(proxy) == .orderedSame else { return }
        Task { await PolymarketRefresh.positionsAndBalance(proxy: proxy, wallet: wallet, positions: positions) }
      }
  }
}
