// Port of src/features/polymarket/screens/polymarket-event-screen/PolymarketEventScreen.tsx
// EventSheet: horizontal padding 24, top 96, section gap 28.
//   header: title 30 heavy, gap 16, icon 64 radius 9, volume 15 bold
//   chart + timeframe; outcomes: row height 66 radius 24 gap 8
// Sports overview: competition 28, title 26, volume 15; box score status 15,
//   score surface radius 24, padding 16/12, participant rows min-height 28, gap 10.
//   separator 1; about: title 20 heavy, rules card; loading/error.
import SwiftUI

struct PolymarketEventScreen: View {
  let eventId: String
  var initialEvent: PolymarketEvent? = nil
  var game: SportsGame? = nil
  var competition: SportsScope? = nil
  var initialOutcome: SportsOutcome? = nil
  @Environment(AppModel.self) private var app
  @State private var positions = PolymarketBrowseStore()
  @State private var selectedPosition: PolymarketPosition?
  @State private var store = PolymarketStore()
  @State private var sports = SportsStore()
  @State private var liveTokens = LiveTokenStore.shared
  @State private var visibleMarketTokens: [String: String] = [:]
  @State private var selectedBetType = "moneyline"
  @State private var selectedLines: [String: Double] = [:]
  @State private var metadata: [PolymarketMarketMetadata] = []
  @State private var selectedMarket: PolymarketMarket?
  @State private var selectedOutcome: Int?
  @State private var showRules = false
  @State private var showAll = false
  @State private var initialTradeToken: String?
  @State private var entryError = false
  @State private var showResolved = false
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    NavigationStack {
      ScrollView(showsIndicators: false) {
        VStack(alignment: .leading, spacing: 28) {
          if store.event?.closed != true, let currentGame = sports.eventGames[eventId] ?? game {
            sportsOverview(currentGame)
          }
          if let event = store.event {
            if event.closed == true {
              resolvedHeader(event)
              if let currentGame = sports.eventGames[eventId] ?? game { sportsOverview(currentGame) }
            }
            if game == nil && sports.eventGames[eventId] == nil { header(event) }
            if event.closed != true && game == nil && !event.hasGame {
              let markets = chartMarkets(event)
              PolymarketHistoryChart(
                tokenIDs: markets.compactMap { $0.tokenIDs.first },
                labels: markets.map { market in
                  market.outcomeNames == ["Yes", "No"] ? (market.groupItemTitle ?? String(market.question.prefix(27)) + "…") : (market.outcomeNames.first ?? "Unknown")
                },
                seriesColors: markets.map { store.marketColors(for: $0).color.color(isDark: colorScheme == .dark) }
              )
            }
            let eventPositions = positions.positions.filter { $0.eventId == eventId }
            if !eventPositions.isEmpty {
              VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 10) {
                  Text("􁎢").font(.custom(RainbowWeight.bold.rawValue, size: 17))
                    .foregroundStyle(colorScheme == .dark ? RColor.label.opacity(0.4) : (store.eventColor ?? PolymarketTeamColors.colorBySeed(event.id)).color(isDark: false))
                  RText(L.t("predictions.event.open_positions"), .title20, weight: .heavy)
                }
                VStack(spacing: 12) {
                  ForEach(eventPositions) { position in
                    PolymarketPositionRow(position: position, showEventTitle: false, onAction: { selectedPosition = position })
                  }
                }
              }
              Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
            }
            if event.markets != nil {
              if game != nil || event.hasGame { sportsMarkets(event) } else { markets(event) }
            } else {
              eventDetailsStatus
            }
            Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
            about(event)
          } else {
            eventDetailsStatus
          }
        }.padding(.horizontal, 24).padding(.top, 96).padding(.bottom, 24).panModalContent()
      }
      // PolymarketEventScreen.tsx:262-300 measures the 96pt content inset from the full-screen top;
      // the presenting sheet draws the fixed safe-area handle above the scroll content.
      .ignoresSafeArea(.container, edges: .top)
      // PolymarketEventScreen.tsx:52-55 composites 92% black over the event color.
      .background((colorScheme == .dark ? (store.event.map { (store.eventColor ?? PolymarketTeamColors.colorBySeed($0.id)).color(isDark: true).interpolated(to: .black, t: 0.92) } ?? RColor.Polymarket.fundingBackgroundDark) : RColor.surfaceSecondary).ignoresSafeArea())
      .task(id: app.account?.address) {
        guard let owner = app.account?.address else {
          await positions.loadPositions(address: nil)
          return
        }
        await store.loadWallet(owner: owner)
        await positions.loadPositions(address: store.walletAddress)
      }
      .task {
        async let extra = try? PolymarketMarketAPI.metadata(eventID: eventId)
        await store.load(eventId: eventId, initialEvent: initialEvent)
        metadata = await extra ?? []
        if let outcome = initialOutcome {
          if let market = store.event?.markets?.first(where: { $0.id == outcome.marketId }),
             let index = outcome.outcomeIndex, index >= 0, index < market.outcomeNames.count,
             let token = outcome.tokenId {
            initialTradeToken = token
            selectedOutcome = index
            selectedMarket = market
          } else {
            entryError = true
          }
        }
      }
      .task(id: "\(eventId):\(scenePhase)") {
        guard scenePhase == .active else { return }
        // RN sportsStore.ts:106,318-320 uses a 60-second event staleness window.
        while !Task.isCancelled {
          await sports.refreshEvent(eventId)
          do { try await Task.sleep(for: .seconds(60)) } catch { break }
        }
      }
      .panModalSheet(item: $selectedMarket, onDismiss: { initialTradeToken = nil }, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1, avoidsKeyboard: true) { market in
        if let event = store.event {
          if let index = selectedOutcome {
            let ids = market.tokenIDs
            PolymarketTradeSheet(market: market, event: event, outcomeIndex: index, tokenID: initialTradeToken ?? (index < ids.count ? ids[index] : nil))
          } else {
            PolymarketMarketSheet(market: market, event: event, metadata: metadata.first { $0.id == market.id })
          }
        }
      }
      .panModalSheet(item: $selectedPosition, onDismiss: {
        Task { await positions.loadPositions(address: store.walletAddress) }
      }, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { position in
        if position.redeemable {
          PolymarketRedeemPositionSheet(position: position)
        } else {
          PolymarketSellPositionSheet(position: position)
        }
      }
      .onReceive(PolymarketPositionRefresh.publisher) { proxy in
        refreshPositionChange(proxy)
      }
      .panModalSheet(isPresented: $showRules, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
        if let description = store.event?.description { PolymarketMarketDescriptionSheet(description: description) }
      }
      .alert(L.t("sports.entry_error"), isPresented: $entryError) {
        Button(L.t("button.ok"), role: .cancel) {}
      }
      // MarketRow.tsx:61-65 subscribes each visible outcome's sell token.
      .liveTokenSubscription(tokenIDs: Set(visibleMarketTokens.values.filter { !$0.isEmpty }.map { "\($0):polymarket:sell" }), route: .predictionEvent)
    }
  }

  // PolymarketEventScreen.tsx:48-50,97-105,112-129 preserves route data and shows status only for missing markets.
  @ViewBuilder private var eventDetailsStatus: some View {
    if store.error != nil && !store.isLoading {
      VStack(spacing: 20) {
        RText(L.t("sports.event_error"), .body17, weight: .bold, token: .labelSecondary, align: .center)
        Button { Task { await store.load(eventId: eventId, force: true, initialEvent: initialEvent) } } label: {
          RText(L.t("sports.retry"), .body17, weight: .bold, token: .accent)
            .frame(height: 44).padding(.horizontal, 20)
            .rainbowBackground(.fillTertiary, in: RoundedRectangle(cornerRadius: 22))
        }
      }.frame(maxWidth: .infinity).padding(.vertical, 28)
    } else {
      Skeleton { VStack(alignment: .leading, spacing: 16) { FakeText(width: 180, height: 20); FakeText(width: 120); FakeText(width: 220, height: 40) } }
        .frame(height: 100)
    }
  }

  private func refreshPositionChange(_ proxy: String) {
    guard store.walletAddress?.caseInsensitiveCompare(proxy) == .orderedSame else { return }
    Task { await PolymarketRefresh.positionsAndBalance(proxy: proxy, wallet: store, positions: positions) }
  }

  private func sportsOverview(_ game: SportsGame) -> some View {
    VStack(alignment: .leading, spacing: 24) {
      if let competition = game.competitionIds.first.flatMap({ sports.catalog?.scope($0) }) ?? competition {
        HStack(spacing: 8) {
          // PolymarketEventScreen.tsx:175-186 uses bundled competition artwork when available.
          if RColor.Sports.icons[competition.id] != nil {
            Image("Sports-\(competition.id)").resizable().scaledToFit().frame(width: 28, height: 28)
          } else {
            SportsImage(url: competition.imageUrl, size: 28, name: competition.name)
          }
          RText(competition.name, .title20, weight: .bold)
        }
      }
      VStack(alignment: .leading, spacing: 16) {
        RText(game.participants.map { sportsParticipantName($0).display }.joined(separator: " \(L.t("predictions.sports.vs")) "), .heading26, weight: .heavy)
        if let volume = store.event?.volume ?? game.volumeUsd.flatMap(Double.init) {
          RText("\(compactVolume(volume)) \(L.t("market_data.vol"))", .sub15, weight: .bold, token: .labelQuaternary)
        }
      }
      VStack(spacing: 12) {
        HStack(spacing: 8) {
          if game.status == "GAME_STATUS_LIVE" && game.interruption != "GAME_INTERRUPTION_DELAYED" && game.interruption != "GAME_INTERRUPTION_SUSPENDED" {
            Circle().fill(Color.red50).frame(width: 8, height: 8)
          }
          RText(gameStatus(game), .sub15, weight: .heavy, resolvedColor: { [self] mode, contextAccent in game.status == "GAME_STATUS_LIVE" && game.interruption != "GAME_INTERRUPTION_DELAYED" && game.interruption != "GAME_INTERRUPTION_SUSPENDED" ? .red50 : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
          if game.status == "GAME_STATUS_LIVE" {
            if let period = game.period { RText(period, .sub15, weight: .bold, token: .labelTertiary) }
            if let clock = game.clock { RText(clock, .sub15, weight: .bold, token: .labelTertiary).monospacedDigit() }
          }
        }.frame(maxWidth: .infinity)
        if !game.scoreColumns.isEmpty {
          VStack(spacing: 12) {
            ForEach(Array(game.participants.prefix(2).enumerated()), id: \.offset) { index, participant in
              if index > 0 { Rectangle().fill(RColor.separatorSecondary).frame(height: 1) }
              HStack(spacing: 10) {
                SportsImage(url: participant.imageUrl, size: 24, name: participant.name)
                RText(participant.name, .body17, weight: .bold, numberOfLines: 2)
                  .frame(maxWidth: .infinity, alignment: .leading)
                SportsGameScore(score: game.scoreColumns, participantIndex: index)
              }.frame(minHeight: 28)
            }
          }.padding(.horizontal, 16).padding(.vertical, 12)
            .background(colorScheme == .dark ? RColor.Polymarket.white02 : RColor.Polymarket.black02, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(RColor.separatorSecondary, lineWidth: 2))
        }
      }
    }
  }

  private static let isoDateFormatter = ISO8601DateFormatter()
  private static let fractionalDateFormatter: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }()
  private static let fullDateFormatter: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withFullDate]
    return formatter
  }()
  private static let resolvedTime12Formatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "hh:mm a"
    return formatter
  }()
  private static let resolvedTime24Formatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm"
    return formatter
  }()

  private func gameStatus(_ game: SportsGame) -> String {
    if let label = sportsGameStatusLabel(game) { return label }
    guard let raw = game.startTime else { return "" }
    let date = Self.isoDateFormatter.date(from: raw) ?? Self.fractionalDateFormatter.date(from: raw)
    return date?.formatted(date: .abbreviated, time: .shortened) ?? ""
  }

  // polymarketChartStore.ts:175-185,275-283 selects the top three active markets in reverse price order.
  private func chartMarkets(_ event: PolymarketEvent) -> [PolymarketMarket] {
    Array((event.markets ?? [])
      .filter { $0.active == true && $0.closed != true && !$0.tokenIDs.isEmpty }
      .sorted { (Double($0.prices.first ?? "") ?? 0) > (Double($1.prices.first ?? "") ?? 0) }
      .prefix(3).reversed())
  }

  private func sportsMarkets(_ event: PolymarketEvent) -> some View {
    let order = ["moneyline", "tennis_first_set_winner", "first_half_moneyline", "child_moneyline", "both_teams_to_score", "spreads", "first_half_spreads", "totals", "first_half_totals", "tennis_match_totals", "tennis_set_handicap", "tennis_set_totals", "tennis_first_set_totals"]
    let supported = order + ["ufc_method_of_victory", "ufc_go_the_distance"]
    let labels = ["moneyline": "Winner", "tennis_first_set_winner": "1st Set Winner", "first_half_moneyline": "First Half", "spreads": "Spreads: Full Match", "first_half_spreads": "Spreads: First Half", "totals": "Totals: Full Match", "first_half_totals": "Totals: First Half", "tennis_match_totals": "Total Games", "tennis_set_handicap": "Set Handicap", "tennis_set_totals": "Total Sets", "tennis_first_set_totals": "1st Set Total Games"]
    let grouped = Dictionary(grouping: (event.markets ?? []).filter { supported.contains($0.sportsMarketType ?? "") }, by: { $0.sportsMarketType ?? "" })
    let sourceTypes = (event.markets ?? []).compactMap(\.sportsMarketType).reduce(into: [String]()) { types, type in
      if supported.contains(type) && !types.contains(type) { types.append(type) }
    }
    let orderedTypes = sourceTypes.enumerated().sorted {
      let left = order.firstIndex(of: $0.element) ?? -1
      let right = order.firstIndex(of: $1.element) ?? -1
      return left == right ? $0.offset < $1.offset : left < right
    }.map(\.element)
    let types = ["moneyline", "spreads", "totals", "other"].filter { type in orderedTypes.contains { sportsBetType($0) == type } }
    let selected = types.contains(selectedBetType) ? selectedBetType : types.first
    let visibleGroups = orderedTypes.filter { sportsBetType($0) == selected }
    return VStack(alignment: .leading, spacing: 24) {
      if types.count > 1 {
        HStack(spacing: 8) {
          ForEach(types, id: \.self) { type in
            Button { selectedBetType = type } label: {
              VStack(spacing: 8) {
                // TextIcon.tsx:55 uses the bundled SF Rounded face, not the system text font.
                Text(type == "moneyline" ? "􀢊" : type == "spreads" ? "􀄭" : type == "totals" ? "􂝔" : "􀬎")
                  .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
                RText(L.t("predictions.bet_types.\(type == "moneyline" ? "winner" : type)"), .sub15, weight: .bold)
              }.frame(maxWidth: .infinity, minHeight: 64)
            }
            .background(type == selected ? (colorScheme == .dark ? RColor.Polymarket.white06 : RColor.Polymarket.black06) : Color.clear, in: RoundedRectangle(cornerRadius: 17))
          }
        }
      }
      ForEach(visibleGroups, id: \.self) { type in
        let items = grouped[type] ?? []
        let lineBased = sportsBetType(type) == "spreads" || sportsBetType(type) == "totals"
        let sorted = items.sorted { abs($0.line ?? 0) < abs($1.line ?? 0) }
        let main = type == "spreads" ? event.spreadsMainLine : type == "totals" ? event.totalsMainLine : nil
        let chosen = selectedLines[type] ?? abs(main ?? sorted.first?.line ?? 0)
        let market = sorted.first { abs($0.line ?? 0) == chosen } ?? main.flatMap { main in sorted.first { abs($0.line ?? 0) == abs(main) } } ?? sorted.first
        VStack(alignment: .leading, spacing: 24) {
          if type != visibleGroups.first { Rectangle().fill(RColor.separatorSecondary).frame(height: 1) }
          if sportsBetType(type) != "other" {
            HStack(spacing: 10) {
              if ["moneyline", "tennis_first_set_winner", "spreads", "totals"].contains(type) {
                Text("􁙌").font(.custom(RainbowWeight.heavy.rawValue, size: 17)).foregroundStyle(RColor.labelQuaternary)
              } else if ["first_half_moneyline", "first_half_spreads", "first_half_totals"].contains(type) {
                Text("½").font(.system(size: 17, weight: .heavy)).foregroundStyle(RColor.labelQuaternary)
              }
              RText(labels[type] ?? type, .title20, weight: .heavy)
            }
          }
          if lineBased, let market {
            if sorted.count > 1 {
              ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                  ForEach(sorted) { item in
                    let line = abs(item.line ?? 0)
                    Button(line.formatted()) { selectedLines[type] = line }
                      .font(.custom(RainbowWeight.bold.rawValue, size: 15))
                      .padding(.horizontal, 16).frame(height: 36)
                      .background(line == abs(market.line ?? 0) ? (colorScheme == .dark ? RColor.Polymarket.white06 : RColor.Polymarket.black06) : Color.clear, in: RoundedRectangle(cornerRadius: 17))
                      .overlay(RoundedRectangle(cornerRadius: 17).stroke(line == abs(market.line ?? 0) ? (colorScheme == .dark ? RColor.Polymarket.white06 : RColor.Polymarket.black03) : .clear, lineWidth: 2))
                  }
                }.padding(6)
              }.overlay(RoundedRectangle(cornerRadius: 28).stroke(RColor.separatorSecondary, lineWidth: 4 / 3))
            }
            VStack(spacing: 8) {
              ForEach(Array(market.outcomeNames.enumerated()), id: \.offset) { index, outcome in
                outcomeRow(market: market, title: "\(outcome) \(sportsBetType(type) == "spreads" ? (index == 0 ? "-" : "+") : "")\(abs(market.line ?? 0).formatted())", index: index, single: true)
              }
            }
          } else {
            if type == "moneyline", items.count == 3, items.allSatisfy({ $0.outcomeNames == ["Yes", "No"] }) {
              VStack(spacing: 8) {
                ForEach(items) { market in
                  outcomeRow(market: market, title: market.groupItemTitle ?? market.question, index: 0, single: false)
                }
              }
            } else {
              ForEach(items) { market in
                if sportsBetType(type) == "other" {
                  if market.id != items.first?.id { Rectangle().fill(RColor.separatorSecondary).frame(height: 1) }
                  RText(market.groupItemTitle ?? market.question, .title20, weight: .heavy)
                }
                VStack(spacing: 8) {
                  ForEach(Array(market.outcomeNames.enumerated()), id: \.offset) { index, outcome in
                    outcomeRow(market: market, title: outcome, index: index, single: true)
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  private func sportsBetType(_ type: String) -> String {
    if ["moneyline", "first_half_moneyline", "tennis_first_set_winner"].contains(type) { return "moneyline" }
    if ["spreads", "first_half_spreads"].contains(type) { return "spreads" }
    if ["totals", "first_half_totals", "tennis_match_totals", "tennis_set_handicap", "tennis_set_totals", "tennis_first_set_totals"].contains(type) { return "totals" }
    return "other"
  }

  private func markets(_ event: PolymarketEvent) -> some View {
    let markets = event.markets ?? []
    let active = markets.filter { $0.closed != true }
    let resolved = markets.filter { $0.closed == true }
    return VStack(alignment: .leading, spacing: 20) {
      // MarketsSection.tsx:32-39 includes the event-colored outcomes icon.
      HStack(spacing: 10) {
        Text("􀢊").font(.custom(RainbowWeight.bold.rawValue, size: 17))
          .foregroundStyle(colorScheme == .dark ? RColor.label.opacity(0.4) : (store.eventColor ?? PolymarketTeamColors.colorBySeed(event.id)).color(isDark: false))
        RText(L.t("predictions.event.outcomes"), .title20, weight: .heavy)
      }
      if markets.count == 1, let market = markets.first {
        VStack(spacing: 8) {
          ForEach(Array(market.outcomeNames.enumerated()), id: \.offset) { index, outcome in
            outcomeRow(market: market, title: outcome, index: index, single: true)
          }
        }
      } else {
        VStack(spacing: 8) {
          ForEach(showAll ? active : Array(active.prefix(10))) { market in
            outcomeRow(market: market, title: market.groupItemTitle ?? market.question, index: 0, single: false)
          }
          if active.count > 10 {
            Button(L.t(showAll ? "predictions.event.show_less" : "predictions.event.show_more")) { showAll.toggle() }
              .font(.custom(RainbowWeight.bold.rawValue, size: 17)).frame(maxWidth: .infinity).frame(height: 44)
              .buttonStyle(.pressAnimation())
          }
          if !resolved.isEmpty && (active.isEmpty || showAll || active.count <= 10) {
            if active.isEmpty || showResolved {
              ForEach(resolved) { market in
                outcomeRow(market: market, title: market.groupItemTitle ?? market.question, index: 0, single: false)
              }
            }
            if !active.isEmpty {
              Button("\(L.t(showResolved ? "predictions.event.hide_resolved" : "predictions.event.show_resolved")) \(resolved.count)") { showResolved.toggle() }
                .font(.custom(RainbowWeight.heavy.rawValue, size: 17)).frame(maxWidth: .infinity).frame(height: 40)
                .background(RColor.fill, in: Capsule()).buttonStyle(.pressAnimation())
            }
          }
        }
      }
    }
  }

  private func outcomeRow(market: PolymarketMarket, title: String, index: Int, single: Bool) -> some View {
    let ids = market.tokenIDs
    let fallback = single || game != nil || store.event?.hasGame == true ? (index < market.prices.count ? Double(market.prices[index]) : nil) : (market.lastTradePrice ?? 0)
    let price = index < ids.count ? (liveTokens.quote(for: "\(ids[index]):polymarket:sell").flatMap { Double($0.price) } ?? fallback) : fallback
    let resolved = single ? (market.version == "v2" ? market.resolutionStatus == "resolved" : ((market.version == nil || market.version == "v1") && market.umaResolutionStatus == "resolved")) : (game == nil && store.event?.hasGame != true && market.closed == true)
    let won = market.prices.firstIndex(of: "1") == index
    let outcome = index < market.outcomeNames.count ? market.outcomeNames[index] : title
    let threeWay = !single && market.sportsMarketType == "moneyline" && (game != nil || store.event?.hasGame == true)
    let multiMarket = !single && game == nil && store.event?.hasGame != true && market.closed != true
    let teamOutcome = threeWay ? title : outcome
    let teamIndex = threeWay ? ((store.event?.markets ?? []).filter { $0.sportsMarketType == "moneyline" }.firstIndex { $0.id == market.id } ?? 0) : index
    let team = PolymarketTeamColors.isTeamBasedOutcome(teamOutcome) && !(threeWay && teamIndex == 1) ? PolymarketTeamColors.team(outcome: teamOutcome, outcomeIndex: teamIndex, teams: store.teams) : nil
    let participant = team.flatMap { team in (sports.eventGames[eventId] ?? game)?.participants.first { $0.id == String(team.id) } }
    let teamImage = participant?.imageUrl ?? team?.logo
    // MarketsSection.tsx:85-89 colors multi-market rows by market, not the Yes outcome.
    let accent = (multiMarket ? store.marketColors(for: market).color : threeWay ? PolymarketTeamColors.outcomeColors(market: market, outcome: title, outcomeIndex: teamIndex, teams: store.teams) : store.outcomeAccent(market: market, outcomeIndex: index)).color(isDark: colorScheme == .dark)
    return Button {
      selectedOutcome = single ? index : nil
      selectedMarket = market
    } label: {
      HStack(spacing: 12) {
        if resolved && !single, store.event?.showMarketImages == true, let icon = market.icon {
          SportsImage(url: icon, size: 40, name: title).clipShape(RoundedRectangle(cornerRadius: 9))
        } else if !(resolved && !single) && (outcome.lowercased() == "over" || outcome.lowercased() == "under") {
          let over = outcome.lowercased() == "over"
          let color = over ? RColor.Polymarket.overGreen : Color.red50
          Text(over ? "􀄨" : "􀄩").font(.custom(RainbowWeight.heavy.rawValue, size: 15)).foregroundStyle(color)
            .shadow(color: color.opacity(0.6), radius: 40)
            .frame(width: 32, height: 32)
            .background(LinearGradient(colors: [color.reinterpretedAsSRGB().opacity(0.12), .clear], startPoint: UnitPoint(x: 0.3, y: 0), endPoint: UnitPoint(x: 0.7, y: 1)), in: RoundedRectangle(cornerRadius: 10))
        } else if !(resolved && !single), let teamImage {
          SportsImage(url: teamImage, size: 40, name: team?.name ?? outcome).clipShape(RoundedRectangle(cornerRadius: 9))
        }
        VStack(alignment: .leading, spacing: 12) {
          HStack(spacing: 8) {
            RText(title, .body17, weight: .bold, token: resolved && !single && !won ? .labelTertiary : .label, numberOfLines: 1)
            if multiMarket, let change = market.oneDayPriceChange, abs(change) >= 0.01 {
              let color = change > 0 ? RColor.positive : RColor.negative
              HStack(spacing: 3) {
                Text("􀛤").font(.custom(RainbowWeight.heavy.rawValue, size: 8))
                  .rotationEffect(.degrees(change > 0 ? 0 : 180))
                RText("\(abs(floor(change * 100 + 0.5)).formatted(.number.precision(.fractionLength(0...2))))%", .sub15, weight: .heavy, color: color)
              }.foregroundStyle(color)
            }
          }
          if ((multiMarket || (resolved && !single)) && market.volume != nil) || (market.isInReview && !(resolved && !single)) {
            HStack(spacing: 8) {
              if (multiMarket || (resolved && !single)), let volume = market.volume, let value = Double(volume) {
                RText(compactVolume(value), .sub15, weight: .bold, token: .labelSecondary)
                  .opacity(resolved && !single ? 0.7 : 1)
              }
              if market.isInReview && !(resolved && !single) {
                if multiMarket && market.volume != nil { Circle().fill(RColor.labelSecondary).frame(width: 4, height: 4) }
                RText(L.t("predictions.in_review"), .sub15, weight: .bold, color: colorScheme == .dark ? .yellow50 : .yellow60)
              }
            }
          }
        }
        Spacer()
        if resolved {
          HStack(spacing: 6) {
            if !single {
              Text(won ? "􀆅" : "􀆄").font(.custom(RainbowWeight.heavy.rawValue, size: 13)).foregroundStyle(.white) // ResolvedMarketRow.tsx:87-90
            }
            RText(L.t(won ? "predictions.outcomes.yes_badge" : "predictions.outcomes.no_badge"), .sub15, weight: .heavy, color: .white)
          }
          .padding(.horizontal, 12).frame(height: 36)
          .background {
            if !single {
              Capsule().fill((colorScheme == .dark ? (won ? RColor.Polymarket.wonDark : RColor.Polymarket.lostDark) : (won ? RColor.positive : RColor.negative)).shadow(.inner(color: store.marketColors(for: market).color.color(isDark: colorScheme == .dark).opacity(0.24), radius: 2.5, x: 0, y: 1)))
            } else {
              Capsule().fill(won ? RColor.positive : RColor.negative)
            }
          }
          .overlay {
            if !single { Capsule().strokeBorder(RColor.Polymarket.white12, lineWidth: 2) }
          }
        } else if let price, price.isFinite, (0...1).contains(price) {
          RText("\(formattedOutcomePrice(price, tick: market.orderPriceMinTickSize))%", .heading26, weight: .heavy, color: accent)
            .shadow(color: accent.opacity(0.6), radius: 20)
            .padding(.horizontal, 12).frame(height: 46)
            .background {
              RoundedRectangle(cornerRadius: 16)
                .fill(colorScheme == .dark ? Color.clear : Color.white)
                .overlay(RoundedRectangle(cornerRadius: 16).fill(
                  LinearGradient(colors: colorScheme == .dark ? [accent.reinterpretedAsSRGB().opacity(0.16), accent.reinterpretedAsSRGB().opacity(0.08)] : [accent.reinterpretedAsSRGB().opacity(0.14), accent.reinterpretedAsSRGB().opacity(0.14)], startPoint: .top, endPoint: .bottom)))
            }
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(accent.opacity(colorScheme == .dark ? 0.06 : 0.03), lineWidth: colorScheme == .dark ? 2.5 : 4 / 3))
        }
      }.padding(.trailing, resolved && !single ? 15 : 10).frame(height: 66)
        .background(LinearGradient(stops: resolved && !single ? [.init(color: .clear, location: 0.06), .init(color: colorScheme == .dark ? RColor.Polymarket.white10 : RColor.Polymarket.white89, location: 1)] : [.init(color: .clear, location: 0), .init(color: colorScheme == .dark ? accent.reinterpretedAsSRGB().opacity(0.14) : RColor.Polymarket.white89, location: 1)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(LinearGradient(stops: resolved && !single ? [.init(color: .clear, location: 0.06), .init(color: RColor.Polymarket.white02, location: 1)] : [.init(color: .clear, location: 0), .init(color: colorScheme == .dark ? accent.reinterpretedAsSRGB().opacity(0.06) : .white, location: 1)], startPoint: .leading, endPoint: .trailing), lineWidth: resolved && !single || colorScheme == .dark ? 2.5 : 4 / 3))
        .padding(.trailing, -4)
    }.disabled(resolved || (single && index >= ids.count)).buttonStyle(.pressAnimation(scaleTo: 0.95))
      .onAppear { visibleMarketTokens["\(market.id):\(index)"] = index < ids.count && !resolved ? ids[index] : "" }
      .onChange(of: ids) { _, newIDs in
        let key = "\(market.id):\(index)"
        if visibleMarketTokens[key] != nil { visibleMarketTokens[key] = index < newIDs.count && !resolved ? newIDs[index] : "" }
      }
      .onChange(of: resolved) { _, isResolved in
        let key = "\(market.id):\(index)"
        if visibleMarketTokens[key] != nil { visibleMarketTokens[key] = index < ids.count && !isResolved ? ids[index] : "" }
      }
      .onDisappear { visibleMarketTokens.removeValue(forKey: "\(market.id):\(index)") }
  }

  private func formattedOutcomePrice(_ price: Double, tick: Double?) -> String {
    let tick = tick.flatMap { $0 > 0 && $0.isFinite ? $0 : nil } ?? 0.01
    let rounded = ceil(price / tick) * tick
    return (rounded * 100).formatted(.number.precision(.fractionLength(0...3)))
  }

  private func header(_ event: PolymarketEvent) -> some View {
    HStack(alignment: .top, spacing: 16) {
      VStack(alignment: .leading, spacing: 20) {
        RText(event.title, .heading30, weight: .heavy)
        if let volume = event.volume { RText("\(compactVolume(volume)) \(L.t("market_data.vol"))", .sub15, weight: .bold, token: .labelQuaternary) }
      }.frame(maxWidth: .infinity, alignment: .leading)
      AsyncImage(url: event.icon.flatMap(URL.init(string:))) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
        .frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 9))
    }
  }

  private func compactVolume(_ value: Double) -> String {
    polymarketCompactUSD(value, decimals: 1)
  }

  private func resolvedHeader(_ event: PolymarketEvent) -> some View {
    VStack(spacing: 20) {
      VStack(spacing: 12) {
        HStack(spacing: 4) {
          Image(systemName: "checkmark.circle.fill").font(.system(size: 15, weight: .heavy))
          RText(L.t("predictions.event.market_resolved"), .sub15, weight: .heavy)
        }
        if let raw = event.closedTime, let date = parseDate(raw) {
          RText(formatResolvedTimestamp(date), .caption13, weight: .bold, token: .labelQuaternary)
        }
      }.frame(maxWidth: .infinity)
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
    }
  }

  private func formatResolvedTimestamp(_ date: Date) -> String {
    let calendar = Calendar.current
    let uses12Hour = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") == true
    let formatter = uses12Hour ? Self.resolvedTime12Formatter : Self.resolvedTime24Formatter
    if formatter.locale != .current { formatter.locale = .current }
    let time = formatter.string(from: date)
    let day: String
    if calendar.isDateInToday(date) {
      day = L.t("time.today_caps")
    } else if calendar.isDateInYesterday(date) {
      day = L.t("time.yesterday_caps")
    } else {
      let month = calendar.component(.month, from: date) - 1
      let number = calendar.component(.day, from: date)
      let year = calendar.component(.year, from: date)
      day = "\(L.t("expanded_state.chart.date.months.month_\(String(format: "%02d", month))")) \(String(format: "%02d", number))" + (year == calendar.component(.year, from: Date()) ? "" : ", \(year)")
    }
    return "\(time) \(day)"
  }

  private func parseDate(_ raw: String) -> Date? {
    Self.isoDateFormatter.date(from: raw)
      ?? Self.fractionalDateFormatter.date(from: raw)
      ?? Self.fullDateFormatter.date(from: raw)
  }

  private func about(_ event: PolymarketEvent) -> some View {
    let categories = ["trending": "Trending", "sports": "Sports", "politics": "Politics", "finance": "Finance", "crypto": "Crypto", "geopolitics": "Geopolitics", "earnings": "Earnings", "tech": "Tech", "pop-culture": "Culture", "world": "World", "economy": "Economy", "elections": "Elections", "mention-markets": "Mentions"]
    let endDate = event.endDate.flatMap(parseDate)
    let source = event.resolutionSource.flatMap(URL.init(string:)).flatMap { url in url.host == nil ? nil : url }
    return VStack(alignment: .leading, spacing: 24) {
      HStack(spacing: 10) {
        Text("􀅴").font(.custom(RainbowWeight.bold.rawValue, size: 17))
          .foregroundStyle(colorScheme == .dark ? RColor.label.opacity(0.4) : (store.eventColor ?? PolymarketTeamColors.colorBySeed(event.id)).color(isDark: false))
        RText(L.t("predictions.event.about"), .title20, weight: .heavy)
      }
      if let description = event.description, !description.isEmpty {
        Button { showRules = true } label: {
          VStack(alignment: .leading, spacing: 16) {
            RText(description, .body17, token: .labelSecondary, numberOfLines: 4)
            RText(L.t("predictions.event.show_rules"), .body17, weight: .bold)
          }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
            .background(RColor.fill, in: RoundedRectangle(cornerRadius: 20))
        }.buttonStyle(.pressAnimation(scaleTo: 0.95))
      }
      VStack(spacing: 4) {
        if let date = endDate {
          infoRow(L.t("predictions.event.end_date"), date.formatted(.dateTime.month(.abbreviated).day().year()), icon: "􀐫", highlighted: false)
        }
        if let url = source, let host = url.host {
          Link(destination: url) { infoRow(L.t("predictions.event.resolution_source"), host.replacingOccurrences(of: "www.", with: ""), icon: "􀉣", highlighted: endDate != nil, external: true) }
        }
        if let slug = event.tags?.first?.slug, let label = categories[slug] {
          infoRow(L.t("predictions.event.category"), label, icon: "􀋡", highlighted: ((endDate == nil ? 0 : 1) + (source == nil ? 0 : 1)) % 2 == 1)
        }
      }
    }
  }

  private func infoRow(_ title: String, _ value: String, icon: String, highlighted: Bool, external: Bool = false) -> some View {
    HStack(spacing: 12) {
      Text(icon).font(.custom(RainbowWeight.medium.rawValue, size: 15)).foregroundStyle(RColor.labelSecondary).frame(width: 20)
      RText(title, .body17, weight: .medium, token: .labelSecondary, numberOfLines: 1)
      Spacer(minLength: 0)
      HStack(spacing: 8) {
        RText(value, .body17, weight: .semibold, numberOfLines: 1)
        if external { Text("􀄯").font(.custom(RainbowWeight.medium.rawValue, size: 15)).foregroundStyle(RColor.labelSecondary).frame(width: 20) }
      }
    }.padding(.horizontal, 10).frame(height: 36)
      .background(highlighted ? (colorScheme == .dark ? RColor.Polymarket.white04 : RColor.Polymarket.black03) : .clear, in: RoundedRectangle(cornerRadius: 14))
      .overlay(RoundedRectangle(cornerRadius: 14).stroke(highlighted ? (colorScheme == .dark ? RColor.Polymarket.white02 : RColor.Polymarket.black02) : .clear, lineWidth: 1))
  }
}

// formatNumber in src/helpers/strings.ts:32-69.
func polymarketCompactUSD(_ value: Double, decimals: Int) -> String {
  let magnitude = abs(value)
  let divisor: Double = magnitude >= 1e12 ? 1e12 : magnitude >= 1e9 ? 1e9 : magnitude >= 1e6 ? 1e6 : magnitude >= 1e3 ? 1e3 : 1
  let suffix = divisor == 1e12 ? "T" : divisor == 1e9 ? "B" : divisor == 1e6 ? "M" : divisor == 1e3 ? "K" : ""
  return "$" + (value / divisor).formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(decimals))) + suffix
}
