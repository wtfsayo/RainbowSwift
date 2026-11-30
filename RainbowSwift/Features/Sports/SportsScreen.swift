// Port of src/features/sports/ui/SportsScreen.tsx
import SwiftUI

struct SportsScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @AppStorage(.nativeCurrency) private var currencyCode: String
  var initialScope = "live"
  var predictionsHost = false
  @State private var store = SportsStore()
  @State private var predictionsWallet = PolymarketStore.sharedWallet
  @State private var predictionsPositions = PolymarketBrowseStore.sharedPositions
  @State private var conversionStore = CurrencyConversionStore.shared
  @State private var expanded: Set<String> = []
  @State private var category = "live"
  @State private var path: [String] = []
  @State private var selectedGame: SportsGame?
  @State private var selectedOutcome: PolymarketTradeEntry?
  @State private var searching = false
  @State private var query = ""
  @FocusState private var searchFocused: Bool
  @State private var retrying = false
  @State private var livePulse = false
  @State private var searchTask: Task<Void, Never>?
  @State private var initialized = false
  @State private var scheduleNow = Date()
  @State private var viewport = CGRect.zero
  @State private var cardFrames: [String: CGRect] = [:]

  // RN SportsGamesList.tsx:49-53,92-96 tracks visible list and carousel cards together.
  private var visibleTokenIDs: Set<String> {
    guard viewport.width > 0, viewport.height > 0 else { return [] }
    return Set(store.games.lazy.filter { game in
      guard let frame = cardFrames[game.id], frame.width > 0, frame.height > 0 else { return false }
      let intersection = frame.intersection(viewport)
      return !intersection.isNull && intersection.width * intersection.height >= frame.width * frame.height * 0.01
    }.flatMap { game in
      (game.participants.prefix(2).compactMap { $0.moneylineOutcome?.tokenId } +
       [game.moneyline?.draw?.tokenId].compactMap { $0 }).map { "\($0):polymarket:midpoint" }
    })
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
    .background((predictionsHost ? (colorScheme == .dark ? RColor.Polymarket.fundingBackgroundDark : RColor.surfaceSecondary) : (colorScheme == .dark ? RColor.Polymarket.sportsBackgroundDark : RColor.Polymarket.sportsBackgroundLight)).ignoresSafeArea())
    // RN PolymarketEventScreen.tsx:262-307 uses the event background behind its fixed handle.
    .panModalSheet(item: $selectedGame, onDismiss: refreshPredictions, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, background: colorScheme == .dark ? RColor.Polymarket.fundingBackgroundDark : RColor.surfaceSecondary, showsHandle: true, transitionDuration: 0.3, springDamping: 1) { game in
      PolymarketEventScreen(eventId: game.id, game: game, competition: game.competitionIds.first.flatMap { store.catalog?.scope($0) })
    }
    .panModalSheet(item: $selectedOutcome, onDismiss: refreshPredictions, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1, avoidsKeyboard: true) { selection in
      PolymarketTradeEntrySheet(entry: selection)
    }
    .modifier(PolymarketHostLifecycle(wallet: predictionsWallet, positions: predictionsPositions, active: !predictionsHost, pollPrices: true))
    .liveTokenSubscription(tokenIDs: visibleTokenIDs, route: .other)
    // RN sportsWindowStore.ts:8-20 recalculates at local midnight and on resume.
    .task(id: scenePhase) {
      guard scenePhase == .active else { return }
      scheduleNow = Date()
      while !Task.isCancelled {
        let calendar = Calendar.autoupdatingCurrent
        let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date()))!
        do { try await Task.sleep(for: .seconds(max(0, next.timeIntervalSinceNow))) } catch { return }
        scheduleNow = Date()
        if selectedGame == nil && selectedOutcome == nil {
          if searching { await store.search(query) } else { await store.load(store.destination) }
        }
      }
    }
    .task(id: currencyCode) {
      guard !predictionsHost else { return }
      await conversionStore.refresh(currency: currencyCode)
    }
    .onChange(of: router.sheet) { previous, current in
      if case .polymarket = previous {
        if case .polymarket = current {} else { refreshPredictions() }
      }
    }
    .task(id: "\(scenePhase)-\(selectedGame != nil)-\(selectedOutcome != nil)") {
      // RN sportsStore.ts:122-135 and sportsRequestStore.ts:67-85 refresh only the active page.
      guard scenePhase == .active, selectedGame == nil, selectedOutcome == nil else { return }
      if !initialized {
        await store.load(initialScope)
        guard !Task.isCancelled else { return }
        if initialScope != "live" {
          let prominent = store.catalog?.prominentScopeIds ?? []
          let parent = store.catalog?.parent(initialScope)?.id
          category = prominent.contains(initialScope) ? initialScope : (parent.flatMap { prominent.contains($0) ? $0 : nil } ?? "all")
          path = category == initialScope ? [] : [parent ?? category]
        }
        initialized = true
      } else if searching {
        await store.search(query)
      } else {
        await store.load(store.destination)
      }
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(60)) } catch { break }
        if searching { await store.search(query) } else { await store.load(store.destination) }
      }
    }
  }

  private var sportsContent: some View {
    ScrollViewReader { proxy in
      GeometryReader { geometry in
        ScrollView {
          if predictionsHost {
            VStack(spacing: 0) {
              // RN SportsGamesList.tsx:208-216,251 keeps the hosted header at the list's top.
              Group { if searching { searchBar } else { header } }
                .padding(.top, 16).padding(.bottom, 8).id("sports-top")
              sportsList(height: geometry.size.height)
            }.panModalContent()
          } else {
            sportsList(height: geometry.size.height)
          }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { viewport = $0 }
        .refreshable { if searching { await store.search(query) } else { await store.load(store.destination) } }
        .overlay(alignment: .bottom) {
          if !searching { categories.padding(.bottom, predictionsHost ? 12 : TabBarMetrics.height + 20).ignoresSafeArea(.container, edges: .bottom) }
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
      if !predictionsHost { Color.clear.frame(height: 0).id("sports-top") }
      if searching { directoryRows }
      ForEach(sections, id: \.name) { section in
        sectionView(name: section.name, games: section.games, scopeId: section.scopeId)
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

  private func sectionView(name: String, games: [SportsGame], scopeId: String?) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      sectionHeading(name: name, count: games.count, scopeId: !searching && store.destination == "live" ? scopeId : nil)
      if !searching && store.destination == "live" {
        GeometryReader { geometry in
          ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
              ForEach(games) { game in
                gameButton(game, scopeId: scopeId)
                  .frame(width: geometry.size.width - (games.count == 1 ? 24 : 30))
              }
            }.padding(.horizontal, 12).scrollTargetLayout()
          }.scrollTargetBehavior(.viewAligned)
        }.frame(height: games.contains(where: { $0.moneyline?.kind == "MONEYLINE_KIND_THREE_WAY" }) ? 195 : 166)
      } else {
        ForEach(Array(searching || expanded.contains(name) ? games : Array(games.prefix(2)))) { game in
          gameButton(game, scopeId: scopeId).padding(.horizontal, 12).padding(.bottom, 8)
        }
      }
      if !searching && store.destination != "live" && games.count > 2 {
        Button {
          if expanded.contains(name) { expanded.remove(name) } else { expanded.insert(name) }
        } label: {
          // RN SportsSection.tsx:136-162 places a chevron badge before the label.
          HStack(spacing: 8) {
            RText(expanded.contains(name) ? "􀆇" : "􀆈",
                  RainbowType(size: 10, lineHeight: 20, tracking: 0, weight: .heavy),
                  token: colorScheme == .dark ? .labelQuaternary : .labelTertiary)
              .frame(width: 20, height: 20)
              .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                  .fill(colorScheme == .dark ? AnyShapeStyle(RColor.Polymarket.white16) : AnyShapeStyle(LinearGradient(colors: [RColor.Polymarket.white54, RColor.Polymarket.white81], startPoint: .top, endPoint: .bottom)))
              }
            RText(expanded.contains(name) ? L.t("sports.show_less") : L.t("sports.show_more", ["count": games.count - 2]),
                  .body17, weight: .bold, token: .labelTertiary)
          }.frame(maxWidth: .infinity).frame(height: 44)
        }
        .buttonStyle(.pressAnimation(scaleTo: 0.98))
      }
    }
  }

  private func sectionHeading(name: String, count: Int, scopeId: String?) -> some View {
    Button {
      guard let scopeId else { return }
      // RN SportsSection.tsx:47-55 selects the live group's category.
      let prominent = store.catalog?.prominentScopeIds ?? []
      let parent = store.catalog?.parent(scopeId)?.id
      category = prominent.contains(scopeId) ? scopeId : (parent.flatMap { prominent.contains($0) ? $0 : nil } ?? "all")
      path = category == scopeId ? [] : [parent ?? category]
      navigate(scopeId)
    } label: {
      HStack(spacing: 6) {
        if !searching && store.destination != "live" && name == L.t("sports.live") {
          liveIndicator.frame(width: 16).padding(.trailing, 10)
        }
        RText(name, .heading22, weight: .heavy)
        sectionCount(count)
        if scopeId != nil {
          RText("􀯻", RainbowType(size: 15, lineHeight: 20, tracking: 0, weight: .heavy),
                color: colorScheme == .dark ? RColor.Polymarket.white30 : RColor.Polymarket.black30)
        }
      }.padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 20)
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.98))
    .disabled(scopeId == nil)
  }

  private var liveIndicator: some View {
    ZStack {
      Circle().stroke(RColor.Legacy.red.opacity(0.3), lineWidth: 6).frame(width: 22, height: 22)
        .scaleEffect(livePulse ? 1.10825 : 1)
        .opacity(livePulse ? 0.56 : 1)
        .onAppear {
          if !reduceMotion {
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { livePulse = true }
          }
        }
      Circle().fill(RColor.Legacy.red).frame(width: 8, height: 8)
    }.frame(width: 28, height: 28).accessibilityHidden(true)
  }

  private func sectionCount(_ count: Int) -> some View {
    let isDark = colorScheme == .dark
    return RText(String(count), .caption13, weight: .heavy, token: .labelSecondary)
      .padding(.horizontal, 6).frame(minWidth: 24).frame(height: 24)
      .background {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .fill(isDark ? AnyShapeStyle(RColor.Polymarket.white03) : AnyShapeStyle(LinearGradient(colors: [RColor.Polymarket.white54, RColor.Polymarket.white81], startPoint: .top, endPoint: .bottom)))
      }
      .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(isDark ? RColor.Polymarket.white06 : Color.white, lineWidth: 2))
      .shadow(color: isDark ? RColor.Polymarket.black00 : RColor.Polymarket.black06, radius: 8, y: 2)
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
          // RN sportsStore.ts:192-202 returns an unavailable scope to Live on retry.
          if store.errorStatusCode == 404 && !searching && store.destination != "live" && store.destination != "all" {
            category = "live"
            path = []
            await store.load("live")
          } else if searching {
            await store.search(query)
          } else {
            await store.load(store.destination)
          }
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
              // RN SportsSearch.tsx:17,27 debounces searches by 250 ms.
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
          SportsGameSkeleton().padding(.horizontal, 12).padding(.bottom, 8)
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
                  color: colorScheme == .dark ? RColor.Polymarket.white30 : RColor.Polymarket.black30)
              .frame(width: 16, height: 16)
          }.frame(minHeight: competition ? 56 : 64).contentShape(Rectangle())
        }.buttonStyle(.pressAnimation(scaleTo: 0.98))
        (colorScheme == .dark ? RColor.Polymarket.white04 : RColor.Polymarket.black04)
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
      // RN SportsHeader.tsx:43-72 uses the same pulsing indicator as section headings.
      else if store.destination == "live" { liveIndicator }
      VStack(alignment: .leading, spacing: 10) {
        if let parent = store.catalog?.parent(store.destination) {
          RText(parent.name, .sub15, weight: .semibold, token: .labelQuaternary, numberOfLines: 1)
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
    let summary = predictionsPositions.positionsSummary(prices: predictionsPositions.positionPrices.buy)
    let positions = summary.active
    let total = truncateUSD(predictionsWallet.collateralBalance ?? 0) + summary.truncatedValue
    let value = portfolioCurrency(total * (conversionStore.rate(for: currencyCode) ?? 1))
    let count = total == 0 ? 0 : positions.count
    let label = count == 0 ? "label" : (count == 1 ? "label_positions_singular" : "label_positions_plural")
    return Button {
      router.present(.polymarket(page: .portfolio, destination: nil, category: nil, sportsScope: nil))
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
    AmountFormatting.sportsPortfolioCurrency(value)
  }

  private func refreshPredictions(_ proxy: String) {
    guard predictionsWallet.walletAddress?.caseInsensitiveCompare(proxy) == .orderedSame else { return }
    refreshPredictions()
  }

  private func refreshPredictions() {
    guard !predictionsHost, let proxy = predictionsWallet.walletAddress else { return }
    Task { await PolymarketRefresh.positionsAndBalance(proxy: proxy, wallet: predictionsWallet, positions: predictionsPositions) }
  }

  // RN FloatingTabBar.tsx:42-44,106-146,213-262,297-302: one blurred rail, no selected capsule.
  private var categories: some View {
    HStack(spacing: 8) {
      ScrollViewReader { proxy in
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 16) {
            categoryButton(L.t("sports.live"), id: "live")
            ForEach(store.catalog?.prominentScopeIds ?? [], id: \.self) { id in
              if let scope = store.catalog?.scope(id) { categoryButton(scope.name, id: id) }
            }
            categoryButton(L.t("sports.more"), id: "all")
          }.padding(.horizontal, 16)
        }
        .onChange(of: category) { _, value in
          withAnimation { proxy.scrollTo(value, anchor: .center) }
        }
      }
      .frame(maxWidth: .infinity).frame(height: 46)
      .background { categorySurface }
      .clipShape(Capsule())
      if !predictionsHost {
        Button { searching = true; searchFocused = true; Task { await store.search("") } } label: {
          RText("􀊫", RainbowType(size: 19, lineHeight: 24, tracking: 0, weight: .bold), token: .label)
            .frame(width: 46, height: 46)
            .background { categorySurface }
            .clipShape(Capsule())
        }.buttonStyle(.pressAnimation(scaleTo: 0.86)).accessibilityLabel(L.t("sports.search"))
      }
    }
    .padding(.horizontal, 20)
  }

  private var categorySurface: some View {
    ZStack {
      colorScheme == .dark ? RColor.Polymarket.sportsBackgroundDark : RColor.surfaceSecondary
      RainbowBlurView(style: colorScheme == .dark ? .dark : .light, intensity: colorScheme == .dark ? 9 : 7)
      Capsule().fill(Color.clear.shadow(.inner(color: colorScheme == .dark ? RColor.Polymarket.white15 : .clear, radius: 19.5)))
      Capsule().strokeBorder(colorScheme == .dark ? RColor.Polymarket.white04 : Color.white, lineWidth: 1)
    }
  }

  private func categoryButton(_ title: String, id: String) -> some View {
    Button {
      category = id
      path = []
      navigate(id)
    } label: {
      // FloatingTabBar.tsx:136-139 uses 20pt heavy text on a 46pt rail.
      RText(title, .title20, weight: .heavy, resolvedColor: { [self] mode, contextAccent in category == id ? RForeground.label.resolve(mode: mode, accent: contextAccent) : RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) })
        .frame(height: 46)
    }.id(id).buttonStyle(.pressAnimation(scaleTo: 0.88))
  }

  private func gameButton(_ game: SportsGame, scopeId: String?) -> some View {
    let competitionId = scopeId.flatMap { game.competitionIds.contains($0) ? $0 : nil } ?? game.competitionIds.first
    return SportsGameCard(game: game, competition: competitionId.flatMap { store.catalog?.scope($0) }, competitionId: competitionId,
                   sportId: game.competitionIds.lazy.compactMap { id in
                     store.catalog?.parent(id)?.id ?? store.catalog?.sports.first(where: { $0.id == id })?.id
                   }.first) { outcome, badgeColor in
      // useSportsGamePress.ts:17-20 derives the sheet accent from the pressed badge.
      let accent = PolymarketTeamColors.highContrastColor(badgeColor)
        ?? PolymarketTeamColors.colorBySeed(outcome.tokenId ?? "")
      selectedOutcome = PolymarketTradeEntry(eventID: outcome.eventId, marketID: outcome.marketId, outcomeIndex: outcome.outcomeIndex, tokenID: outcome.tokenId, accent: accent)
    }
    .contentShape(Rectangle())
    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cardFrames[game.id] = $0 }
    .onDisappear { cardFrames.removeValue(forKey: game.id) }
    .onTapGesture {
      // Navigation.tsx:210: prefetchRoute warms the event store as navigation dispatches.
      PolymarketStore.prefetchEvent(game.id)
      selectedGame = game
    }
    .accessibilityIdentifier("sports-game-\(game.id)")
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

  private static let gameDateFormatter = ISO8601DateFormatter()
  private static let fractionalGameDateFormatter: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }()

  private var sections: [(name: String, games: [SportsGame], scopeId: String?)] {
    if searching {
      guard store.searchQuery == query.trimmingCharacters(in: .whitespacesAndNewlines) else { return [] }
      return store.games.isEmpty ? [] : [(L.t("sports.search_results"), store.games, nil)]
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
        return (catalog?.scope(id)?.name ?? id, Array(games.prefix(30)), id)
      }
    }
    // RN browse.ts:24-35 uses local calendar-day boundaries, including DST.
    let calendar = Calendar.autoupdatingCurrent
    let today = calendar.startOfDay(for: scheduleNow)
    let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
    let end = calendar.date(byAdding: .day, value: 7, to: today)!
    let eligible = store.games.filter { game in
      game.competitionIds.contains { $0 == store.destination || store.catalog?.parent($0)?.id == store.destination }
    }
    let live = eligible.filter { $0.status == "GAME_STATUS_LIVE" }
    let scheduled = currentScope?.browseTarget == "SPORT_BROWSE_TARGET_COMPETITIONS" ? [] : eligible.filter { $0.status == "GAME_STATUS_SCHEDULED" }
    let formatter = Self.gameDateFormatter
    let fractionalFormatter = Self.fractionalGameDateFormatter
    func date(_ game: SportsGame) -> Date? {
      guard let raw = game.startTime else { return nil }
      return formatter.date(from: raw) ?? fractionalFormatter.date(from: raw)
    }
    let todayGames = scheduled.filter { guard let value = date($0) else { return false }; return value >= today && value < tomorrow }
    let upcoming = scheduled.filter { guard let value = date($0) else { return false }; return value >= tomorrow && value < end }
    return [(L.t("sports.live"), live), (L.t("sports.today"), todayGames), (L.t("sports.upcoming"), upcoming)].filter { !$0.1.isEmpty }.map { ($0.0, Array($0.1.prefix(30)), store.destination) }
  }
}

