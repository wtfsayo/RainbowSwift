// Port of src/features/sports/ui/SportsScreen.tsx
// SportsGamesList: dark #0B0B0B, safe-area top; header height 44 padding 20
//   scroll list: section heading 22pt, game cards width - 24, 2 collapsed per section
//   floating category bar: left/right 20, Live + prominent categories + More
//   scroll bottom inset + 80; pull to refresh
import SwiftUI

struct SportsScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @AppStorage("nativeCurrency") private var currencyCode = NativeCurrency.usd.code
  var initialScope = "live"
  var predictionsHost = false
  @State private var store = SportsStore()
  @State private var predictionsWallet = PolymarketStore()
  @State private var predictionsPositions = PolymarketBrowseStore()
  @State private var livePrices = PolymarketLivePrices()
  @State private var usdToNativeRate: Decimal?
  @State private var expanded: Set<String> = []
  @State private var category = "live"
  @State private var path: [String] = []
  @State private var selectedGame: SportsGame?
  @State private var selectedOutcome: SelectedSportsOutcome?
  @State private var searching = false
  @State private var query = ""
  @FocusState private var searchFocused: Bool
  @State private var retrying = false
  @State private var livePulse = false
  @State private var searchTask: Task<Void, Never>?
  private var positionTokenIDs: [String] {
    predictionsPositions.positions.filter { !$0.redeemable }.map(\.tokenId).sorted()
  }

  private var currentScope: SportsScope? { store.catalog?.scope(store.destination) }
  private var directory: [SportsScope] {
    if searching {
      let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty, let catalog = store.catalog else { return [] }
      return (catalog.sports + catalog.sports.flatMap { $0.competitions ?? [] })
        .filter { $0.name.localizedCaseInsensitiveContains(text) }
    }
    if store.destination == "all" { return store.catalog?.sports ?? [] }
    if currentScope?.browseTarget == "SPORT_BROWSE_TARGET_COMPETITIONS" { return currentScope?.competitions ?? [] }
    return []
  }

  var body: some View {
    VStack(spacing: 0) {
      if !predictionsHost {
        if searching { searchBar } else { header }
      }
      sportsContent
    }
    .background((predictionsHost ? (colorScheme == .dark ? Color(hex: 0x0C060D) : RColor.surfaceSecondary) : (colorScheme == .dark ? Color(hex: 0x0B0B0B) : Color(hex: 0xFEFFFF))).ignoresSafeArea())
    .sheet(item: $selectedGame, onDismiss: refreshPredictions) { game in
      PolymarketEventScreen(eventId: game.id, game: game, competition: game.competitionIds.first.flatMap { store.catalog?.scope($0) })
    }
    .sheet(item: $selectedOutcome, onDismiss: refreshPredictions) { selection in
      SportsOutcomeTradeSheet(outcome: selection.outcome)
    }
    .task(id: app.account?.address) {
      guard !predictionsHost, let address = app.account?.address else { return }
      await predictionsWallet.loadWallet(owner: address)
    }
    .task(id: predictionsWallet.walletAddress) {
      guard !predictionsHost else { return }
      await predictionsPositions.loadPositions(address: predictionsWallet.walletAddress)
    }
    .task(id: "\(positionTokenIDs.joined(separator: ",")):\(scenePhase)") {
      guard !predictionsHost, scenePhase == .active else { return }
      await livePrices.poll(tokenIDs: positionTokenIDs, interval: .seconds(5))
    }
    .task(id: currencyCode) {
      guard !predictionsHost else { return }
      usdToNativeRate = nil
      if currencyCode.uppercased() == "USD" {
        usdToNativeRate = 1
      } else {
        struct RateResponse: Decodable {
          struct Result: Decodable { let conversionRate: String }
          let result: Result
        }
        let response: RateResponse? = try? await PlatformClient().get("/rates/GetConversionRate", query: [
          URLQueryItem(name: "fromCurrency", value: "usd"),
          URLQueryItem(name: "toCurrency", value: currencyCode.lowercased())
        ])
        guard !Task.isCancelled else { return }
        usdToNativeRate = response.flatMap { Decimal(string: $0.result.conversionRate) }
      }
    }
    .onChange(of: router.sheet) { previous, current in
      if previous == .polymarket && current != .polymarket { refreshPredictions() }
    }
    .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PolymarketBuyPositionsChanged"))) { notification in
      refreshPredictions(notification)
    }
    .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PolymarketSellPositionsChanged"))) { notification in
      refreshPredictions(notification)
    }
    .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PolymarketRedeemPositionsChanged"))) { notification in
      refreshPredictions(notification)
    }
    .task {
      await store.load(initialScope)
      if initialScope != "live" {
        let prominent = store.catalog?.prominentScopeIds ?? []
        let parent = store.catalog?.parent(initialScope)?.id
        category = prominent.contains(initialScope) ? initialScope : (parent.flatMap { prominent.contains($0) ? $0 : nil } ?? "all")
        path = category == initialScope ? [] : [parent ?? category]
      }
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(60))
        guard !Task.isCancelled else { break }
        if searching { await store.search(query) } else { await store.load(store.destination) }
      }
    }
  }

  private var sportsContent: some View {
    ScrollViewReader { proxy in
      GeometryReader { geometry in
        ScrollView {
          if predictionsHost {
            if searching { searchBar } else { header }
          }
          sportsList(height: geometry.size.height)
        }
        .refreshable { if searching { await store.search(query) } else { await store.load(store.destination) } }
        .overlay(alignment: .bottom) {
          if !searching { categories.padding(.bottom, (predictionsHost ? 0 : TabBarMetrics.height) + 20).ignoresSafeArea(.container, edges: .bottom) }
        }
        .onChange(of: router.reselections[.sports]) { _, _ in
          withAnimation { proxy.scrollTo("sports-top", anchor: .top) }
        }
        .onChange(of: store.destination) { _, _ in proxy.scrollTo("sports-top", anchor: .top) }
        .onChange(of: store.searchQuery) { _, _ in proxy.scrollTo("sports-top", anchor: .top) }
      }
    }
  }

  private func sportsList(height: CGFloat) -> some View {
    LazyVStack(alignment: .leading, spacing: 12) {
      Color.clear.frame(height: 0).id("sports-top")
      if searching { directoryRows }
      ForEach(sections, id: \.name) { section in
        sectionView(name: section.name, games: section.games)
      }
      if !searching && !directory.isEmpty {
        if currentScope?.browseTarget == "SPORT_BROWSE_TARGET_COMPETITIONS", !sections.isEmpty {
          RText(L.t("sports.competitions"), .heading22, weight: .heavy).padding(.horizontal, 24).padding(.top, 24)
        }
        directoryRows
      }
      if searching, store.nextPageToken != nil, !store.isLoading {
        Button(L.t("sports.load_more")) { Task { await store.search(query, more: true) } }
          .frame(maxWidth: .infinity).frame(height: 44)
      }
      readStatus(height: height)
    }
    .frame(minHeight: max(0, height - TabBarMetrics.height - 80), alignment: .top)
    .padding(.bottom, TabBarMetrics.height + 80)
  }

  private func sectionView(name: String, games: [SportsGame]) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      sectionHeading(name: name, count: games.count)
      if !searching && store.destination == "live" {
        GeometryReader { geometry in
          ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
              ForEach(games) { game in
                gameButton(game)
                  .frame(width: geometry.size.width - (games.count == 1 ? 24 : 30))
              }
            }.padding(.horizontal, 12).scrollTargetLayout()
          }.scrollTargetBehavior(.viewAligned)
        }.frame(height: games.contains(where: { $0.moneyline?.kind == "MONEYLINE_KIND_THREE_WAY" }) ? 195 : 166)
      } else {
        ForEach(Array(searching || expanded.contains(name) ? games : Array(games.prefix(2)))) { game in
          gameButton(game).padding(.horizontal, 12).padding(.bottom, 8)
        }
      }
      if !searching && store.destination != "live" && games.count > 2 {
        Button(expanded.contains(name) ? L.t("sports.show_less") : L.t("sports.show_more", ["count": games.count - 2])) {
          if expanded.contains(name) { expanded.remove(name) } else { expanded.insert(name) }
        }
        .font(.custom(RainbowWeight.bold.rawValue, size: 17))
        .foregroundStyle(RColor.labelTertiary)
        .frame(maxWidth: .infinity).frame(height: 44)
        .buttonStyle(.pressAnimation(scaleTo: 0.98))
      }
    }
  }

  private func sectionHeading(name: String, count: Int) -> some View {
    HStack(spacing: 6) {
      if !searching && store.destination != "live" && name == L.t("sports.live") {
        liveIndicator
      }
      RText(name, .heading22, weight: .heavy)
      sectionCount(count)
    }.padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 20)
  }

  private var liveIndicator: some View {
    ZStack {
      Circle().stroke(RColor.Legacy.red.opacity(0.3), lineWidth: 6).frame(width: 22, height: 22)
        .scaleEffect(livePulse ? 1.10825 : 1)
        .opacity(livePulse ? 0.56 : 1)
        .onAppear {
          withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { livePulse = true }
        }
      Circle().fill(RColor.Legacy.red).frame(width: 8, height: 8)
    }.frame(width: 16, height: 28).padding(.trailing, 10).accessibilityHidden(true)
  }

  private func sectionCount(_ count: Int) -> some View {
    let isDark = colorScheme == .dark
    return RText(String(count), .caption13, weight: .heavy, token: .labelSecondary)
      .padding(.horizontal, 6).frame(minWidth: 24).frame(height: 24)
      .background {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .fill(isDark ? AnyShapeStyle(Color.white.opacity(0.03)) : AnyShapeStyle(LinearGradient(colors: [.white.opacity(0.54), .white.opacity(0.81)], startPoint: .top, endPoint: .bottom)))
      }
      .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(isDark ? 0.06 : 1), lineWidth: 2))
      .shadow(color: .black.opacity(isDark ? 0 : 0.06), radius: 8, y: 2)
  }

  @ViewBuilder private func readStatus(height: CGFloat) -> some View {
    if store.isLoading && store.games.isEmpty && !retrying {
      sportsSkeleton
    } else if store.isLoading && searching && !retrying {
      ProgressView().frame(maxWidth: .infinity).padding(16)
    } else if store.error != nil || retrying {
      errorStatus(height: height)
    } else if sections.isEmpty && directory.isEmpty && (!searching || !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
      RText(L.t(searching ? "sports.search_empty" : "sports.empty"), .body17, weight: .bold, token: .labelTertiary, align: .center)
        .frame(maxWidth: .infinity)
        .frame(minHeight: max(0, height - TabBarMetrics.height - 136)).padding(28)
    }
  }

  private func errorStatus(height: CGFloat) -> some View {
    VStack(spacing: 24) {
      RText("􀇿", RainbowType(size: 34, lineHeight: 40, tracking: 0, weight: .regular), token: .labelQuaternary)
        .frame(width: 40, height: 40)
      RText(L.t("sports.error"), .title20, weight: .bold, token: .labelSecondary, align: .center)
      Button {
        retrying = true
        Task {
          if searching { await store.search(query) } else { await store.load(store.destination) }
          retrying = false
        }
      } label: {
        HStack(spacing: 8) {
          RText("􀅈", RainbowType(size: 15, lineHeight: 20, tracking: 0, weight: .bold), token: .accent)
            .frame(width: 20, height: 20)
          RText(L.t("sports.retry"), .body17, weight: .bold, token: .accent)
        }.padding(.horizontal, 20).frame(height: 44).background(RColor.fillTertiary, in: Capsule())
      }
      .disabled(retrying).opacity(retrying ? 0.5 : 1)
      .buttonStyle(.pressAnimation(scaleTo: 0.96))
    }
    .frame(maxWidth: .infinity)
    .frame(minHeight: sections.isEmpty && directory.isEmpty ? max(0, height - TabBarMetrics.height - 136) : nil)
    .padding(28)
  }

  private var searchBar: some View {
    HStack(spacing: 12) {
      HStack(spacing: 10) {
        RText("􀊫", RainbowType(size: 17, lineHeight: 22, tracking: 0, weight: .bold), token: .labelTertiary)
        TextField(L.t("sports.search"), text: $query)
          .font(.custom(RainbowWeight.semibold.rawValue, size: 17))
          .focused($searchFocused)
          .submitLabel(.search)
          .onSubmit { searchTask?.cancel(); Task { await store.search(query) } }
          .onChange(of: query) { _, value in
            guard searching else { return }
            searchTask?.cancel()
            searchTask = Task {
              try? await Task.sleep(for: .milliseconds(250))
              guard !Task.isCancelled else { return }
              await store.search(value)
            }
          }
      }.padding(.horizontal, 14).frame(height: 46).background(RColor.fill, in: Capsule())
      Button(L.t("sports.cancel")) {
        searchTask?.cancel()
        searchFocused = false
        searching = false
        query = ""
        Task { await store.load(store.destination) }
      }.font(.custom(RainbowWeight.bold.rawValue, size: 15))
        .buttonStyle(.pressAnimation(scaleTo: 0.96))
    }.padding(.horizontal, 20)
  }

  @ViewBuilder private var sportsSkeleton: some View {
    if store.destination == "all" && !searching {
      ForEach(0..<6, id: \.self) { _ in
        Skeleton {
          HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 12).frame(width: 40, height: 40)
            FakeText(width: 92, height: 16)
          }.padding(.horizontal, 20).frame(height: 66)
        }.frame(height: 66)
      }
    } else {
      let groups = searching ? [3] : store.destination == "live" ? [1, 1, 1] : [2, 1]
      ForEach(Array(groups.enumerated()), id: \.offset) { _, count in
        Skeleton {
          HStack(spacing: 8) {
            FakeText(width: 92, height: 16)
            Capsule().frame(width: 28, height: 20)
          }.padding(.horizontal, 20)
        }.frame(height: 36)
        ForEach(0..<count, id: \.self) { _ in
          SportsGameSkeleton().padding(.horizontal, 12)
        }
      }
    }
  }

  private var directoryRows: some View {
    ForEach(directory) { scope in
      let competition = !searching && currentScope?.browseTarget == "SPORT_BROWSE_TARGET_COMPETITIONS"
      VStack(spacing: 0) {
        Button { open(scope.id) } label: {
          HStack(spacing: competition ? 10 : 14) {
            SportsBadge(scope: scope, size: competition ? 28 : 40)
            RText(scope.name, competition ? .body17 : .title20, weight: .heavy, numberOfLines: 1)
            Spacer()
            RText("􀯻", RainbowType(size: 15, lineHeight: 20, tracking: 0, weight: .heavy),
                  color: (colorScheme == .dark ? Color.white : Color.black).opacity(0.3))
              .frame(width: 16, height: 16)
          }.frame(minHeight: competition ? 56 : 64).contentShape(Rectangle())
        }.buttonStyle(.pressAnimation(scaleTo: 0.98))
        (colorScheme == .dark ? Color.white : Color.black).opacity(0.04)
          .frame(height: 2).padding(.leading, competition ? 38 : 54)
      }.padding(.horizontal, 20)
    }
  }

  private var header: some View {
    HStack(spacing: 14) {
      if !path.isEmpty {
        Button { let previous = path.removeLast(); navigate(previous) } label: {
          RText("􀆉", RainbowType(size: 16, lineHeight: 20, tracking: 0, weight: .heavy), token: .label)
            .frame(width: 30, height: 44)
        }.buttonStyle(.pressAnimation(scaleTo: 0.8))
      }
      if let scope = currentScope { SportsBadge(scope: scope, size: 44) }
      else if store.destination == "live" { Circle().fill(Color.red50).frame(width: 10, height: 10) }
      VStack(alignment: .leading, spacing: 10) {
        if let parent = store.catalog?.parent(store.destination) {
          RText(parent.name, .sub15, weight: .semibold, token: .labelSecondary, numberOfLines: 1)
        }
        RText(currentScope?.name ?? L.t(store.destination == "live" ? "sports.live" : "sports.all_sports"), currentScope == nil ? .heading30 : .title20, weight: .heavy, numberOfLines: 1)
      }
      Spacer()
      if !predictionsHost {
        portfolioButton
        if let account = app.account {
          Button { router.present(.changeWallet) } label: {
            Group {
              if let url = account.avatarURL {
                AccountAvatarImage(url: url) { RColor.Legacy.skeleton }.clipShape(Circle())
              } else {
                Text(account.emoji).font(.system(size: 20)).frame(width: 36, height: 36)
                  .background(account.accentColor, in: Circle())
              }
            }.frame(width: 36, height: 36)
          }.buttonStyle(.pressAnimation(scaleTo: 0.8)).accessibilityLabel(account.displayName)
        }
      }
    }.padding(.horizontal, 20).frame(height: 44)
  }

  private var portfolioButton: some View {
    let positions = predictionsPositions.positions.filter { !$0.redeemable || $0.currentValue != 0 }
    let positionsValue = positions.reduce(Decimal.zero) { total, position in
      if !position.redeemable, let price = livePrices.buy[position.tokenId] {
        return total + Decimal(position.currentSize) * Decimal(price)
      }
      return total + Decimal(position.currentValue)
    }
    let total = truncateUSD(predictionsWallet.collateralBalance ?? 0) + truncateUSD(positionsValue)
    let value = usdToNativeRate.map { portfolioCurrency(total * $0) } ?? "—"
    let count = total == 0 ? 0 : positions.count
    let label = count == 0 ? "label" : (count == 1 ? "label_positions_singular" : "label_positions_plural")
    return Button {
      router.polymarketInitialPage = .portfolio
      router.present(.polymarket)
    } label: {
      HStack(spacing: 6) {
        Image("polymarketLogo").resizable().frame(width: 20, height: 20).opacity(total == 0 ? 0.4 : 1)
        RText(value, .sub15, weight: .bold, token: total == 0 ? .labelQuaternary : .label)
        if count > 0 {
          RText(String(count), .mini11, weight: .heavy, token: .labelSecondary)
            .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20).background(RColor.fill, in: Capsule())
        }
      }.padding(10).frame(height: 40).background(RColor.surfaceSecondary, in: Capsule()).monospacedDigit()
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.9))
    .accessibilityLabel(L.t("predictions.portfolio_button.\(label)", ["value": value, "count": String(count)]))
  }

  private func truncateUSD(_ value: Decimal) -> Decimal {
    let mode: NSDecimalNumber.RoundingMode = value < 0 ? .up : .down
    var input = value
    var result = Decimal()
    NSDecimalRound(&result, &input, 2, mode)
    return result
  }

  private func portfolioCurrency(_ value: Decimal) -> String {
    let currency = NativeCurrency.selected
    let string = AmountFormatting.plainString(value)
    let parts = string.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
    let whole = String(parts[0])
    if value >= 1 && whole.count <= 6 {
      let display = AmountFormatting.nativeDisplay(value, currency: currency)
      return currency.code == "RUB" ? currency.symbol + String(display.dropLast(currency.symbol.count)) : display
    }
    let suffixes: [(Decimal, String)] = [(1_000_000_000_000, "T"), (1_000_000_000, "B"), (1_000_000, "M"), (1_000, "K")]
    if let (divisor, suffix) = suffixes.first(where: { abs(value) >= $0.0 }) {
      return currency.symbol + AmountFormatting.grouped(value / divisor, fractionDigits: currency.decimals) + suffix
    }
    let fraction = parts.count > 1 ? String(parts[1]) : ""
    let leadingZeros = fraction.prefix(while: { $0 == "0" }).count
    let significant = String(fraction.dropFirst(leadingZeros).prefix(2))
    let formattedFraction: String
    if significant.isEmpty {
      formattedFraction = "00"
    } else {
      let digits = significant.padding(toLength: 2, withPad: "0", startingAt: 0)
      if leadingZeros >= 4 {
        let subscripts = Array("₀₁₂₃₄₅₆₇₈₉")
        formattedFraction = "0" + String(String(leadingZeros).compactMap { $0.wholeNumberValue.map { subscripts[$0] } }) + digits
      } else {
        formattedFraction = String(repeating: "0", count: leadingZeros) + digits
      }
    }
    return currency.symbol + whole + "." + formattedFraction
  }

  private func refreshPredictions(_ notification: Notification) {
    guard let proxy = notification.object as? String,
          predictionsWallet.walletAddress?.caseInsensitiveCompare(proxy) == .orderedSame else { return }
    refreshPredictions()
  }

  private func refreshPredictions() {
    guard !predictionsHost, let proxy = predictionsWallet.walletAddress else { return }
    Task {
      async let positions: Void = predictionsPositions.loadPositions(address: proxy)
      async let balance: Void = predictionsWallet.refreshWithdrawalBalance(proxyAddress: proxy)
      _ = await (positions, balance)
    }
  }

  private var categories: some View {
    HStack(spacing: 8) {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 4) {
          categoryButton(L.t("sports.live"), id: "live")
          ForEach(store.catalog?.prominentScopeIds ?? [], id: \.self) { id in
            if let scope = store.catalog?.scope(id) { categoryButton(scope.name, id: id) }
          }
          categoryButton(L.t("sports.more"), id: "all")
        }.padding(5)
      }
      .frame(maxWidth: .infinity)
      .background {
        RainbowBlurView(style: colorScheme == .dark ? .dark : .light, intensity: colorScheme == .dark ? 9 : 7)
          .clipShape(Capsule())
      }
      if !predictionsHost {
        Button { searching = true; searchFocused = true; Task { await store.search("") } } label: {
          RText("􀊫", RainbowType(size: 19, lineHeight: 24, tracking: 0, weight: .bold), token: .label)
            .frame(width: 46, height: 46)
            .background {
              RainbowBlurView(style: colorScheme == .dark ? .dark : .light, intensity: colorScheme == .dark ? 9 : 7)
                .clipShape(Capsule())
            }
        }.buttonStyle(.pressAnimation(scaleTo: 0.86)).accessibilityLabel(L.t("sports.search"))
      }
    }
    .padding(.horizontal, 20)
  }

  private func categoryButton(_ title: String, id: String) -> some View {
    Button {
      category = id
      path = []
      navigate(id)
    } label: {
      RText(title, .caption13, weight: .bold, resolvedColor: { [self] mode, contextAccent in category == id ? RForeground.label.resolve(mode: mode, accent: contextAccent) : RForeground.labelSecondary.resolve(mode: mode, accent: contextAccent) })
        .padding(.horizontal, 14).frame(height: 38)
        .background(category == id ? RColor.fillSecondary : Color.clear, in: Capsule())
    }.buttonStyle(.pressAnimation(scaleTo: 0.98))
  }

  private func gameButton(_ game: SportsGame) -> some View {
    SportsGameCard(game: game, competition: game.competitionIds.first.flatMap { store.catalog?.scope($0) },
                   sportId: game.competitionIds.lazy.compactMap { id in
                     store.catalog?.parent(id)?.id ?? store.catalog?.sports.first(where: { $0.id == id })?.id
                   }.first) { outcome in
      selectedOutcome = SelectedSportsOutcome(outcome: outcome)
    }
    .contentShape(Rectangle())
    .onTapGesture { selectedGame = game }
  }

  private func open(_ id: String) {
    if searching {
      searchTask?.cancel()
      searching = false
      searchFocused = false
      query = ""
      let prominent = store.catalog?.prominentScopeIds ?? []
      let parent = store.catalog?.parent(id)?.id
      category = prominent.contains(id) ? id : (parent.flatMap { prominent.contains($0) ? $0 : nil } ?? "all")
      path = category == id ? [] : [parent ?? category]
      navigate(id)
      return
    }
    path.append(store.destination)
    navigate(id)
  }

  private func navigate(_ id: String) {
    expanded = []
    Task { await store.load(id) }
  }

  private var sections: [(name: String, games: [SportsGame])] {
    if searching {
      guard store.searchQuery == query.trimmingCharacters(in: .whitespacesAndNewlines) else { return [] }
      return store.games.isEmpty ? [] : [(L.t("sports.search_results"), store.games)]
    }
    if store.destination == "live" {
      let catalog = store.catalog
      let grouped = Dictionary(grouping: store.games.filter { $0.status == "GAME_STATUS_LIVE" }) { game in
        catalog?.liveGroupIds.first(where: { id in game.competitionIds.contains(id) || game.competitionIds.contains(where: { catalog?.parent($0)?.id == id }) }) ?? game.competitionIds.first ?? ""
      }
      let order = (catalog?.liveGroupIds ?? []) + (catalog?.sports.flatMap { $0.competitions ?? [] }.map(\.id) ?? [])
      var seen = Set<String>()
      return order.filter { seen.insert($0).inserted }.compactMap { id in
        guard let games = grouped[id], !games.isEmpty else { return nil }
        return (catalog?.scope(id)?.name ?? id, Array(games.prefix(30)))
      }
    }
    let calendar = Calendar.current
    let today = calendar.startOfDay(for: Date())
    let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
    let end = calendar.date(byAdding: .day, value: 7, to: today)!
    let eligible = store.games.filter { game in
      game.competitionIds.contains { $0 == store.destination || store.catalog?.parent($0)?.id == store.destination }
    }
    let live = eligible.filter { $0.status == "GAME_STATUS_LIVE" }
    let scheduled = currentScope?.browseTarget == "SPORT_BROWSE_TARGET_COMPETITIONS" ? [] : eligible.filter { $0.status == "GAME_STATUS_SCHEDULED" }
    func date(_ game: SportsGame) -> Date? {
      guard let raw = game.startTime else { return nil }
      let formatter = ISO8601DateFormatter()
      if let date = formatter.date(from: raw) { return date }
      formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      return formatter.date(from: raw)
    }
    let todayGames = scheduled.filter { guard let value = date($0) else { return false }; return value >= today && value < tomorrow }
    let upcoming = scheduled.filter { guard let value = date($0) else { return false }; return value >= tomorrow && value < end }
    return [(L.t("sports.live"), live), (L.t("sports.today"), todayGames), (L.t("sports.upcoming"), upcoming)].filter { !$0.1.isEmpty }.map { ($0.0, Array($0.1.prefix(30))) }
  }
}

private struct SelectedSportsOutcome: Identifiable {
  let id = UUID()
  let outcome: SportsOutcome
}

private struct SportsOutcomeTradeSheet: View {
  let outcome: SportsOutcome
  @State private var store = PolymarketStore()
  @State private var attempt = 0

  var body: some View {
    Group {
      if let event = store.event, let market = event.markets?.first(where: { $0.id == outcome.marketId }),
         let index = outcome.outcomeIndex, index >= 0, index < market.outcomeNames.count,
         let token = outcome.tokenId, !token.isEmpty {
        PolymarketTradeSheet(market: market, event: event, outcomeIndex: index, tokenID: token)
      } else if store.isLoading {
        ProgressView()
      } else {
        VStack(spacing: 20) {
          RText(L.t("sports.entry_error"), .body17, weight: .bold, token: .labelSecondary, align: .center)
          Button(L.t("sports.retry")) { attempt += 1 }
        }.padding(32)
      }
    }
    .task(id: attempt) {
      guard let eventId = outcome.eventId else { return }
      await store.load(eventId: eventId)
    }
  }
}
