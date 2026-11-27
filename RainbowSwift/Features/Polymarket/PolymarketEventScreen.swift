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
  var game: SportsGame? = nil
  var competition: SportsScope? = nil
  var initialOutcome: SportsOutcome? = nil
  @Environment(AppModel.self) private var app
  @State private var positions = PolymarketBrowseStore()
  @State private var selectedPosition: PolymarketPosition?
  @State private var store = PolymarketStore()
  @State private var metadata: [PolymarketMarketMetadata] = []
  @State private var selectedMarket: PolymarketMarket?
  @State private var selectedOutcome: Int?
  @State private var showRules = false
  @State private var showAll = false
  @State private var initialTradeToken: String?
  @State private var entryError = false
  @State private var showResolved = false
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 28) {
          if let game {
            sportsOverview(game)
          }
          if let event = store.event {
            if event.closed == true {
              RText(L.t("predictions.event.market_resolved"), .caption13, weight: .heavy, token: .labelSecondary)
            }
            if game == nil { header(event) }
            if event.closed != true && game == nil {
              PolymarketHistoryChart(tokenIDs: chartTokenIDs(event))
            }
            markets(event)
            let eventPositions = positions.positions.filter { $0.eventId == eventId }
            if !eventPositions.isEmpty {
              VStack(alignment: .leading, spacing: 20) {
                RText(L.t("predictions.event.open_positions"), .title20, weight: .heavy)
                ForEach(eventPositions) { position in
                  PolymarketPositionRow(position: position, onAction: { selectedPosition = position })
                }
              }
              Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
            }
            Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
            if let description = event.description, !description.isEmpty {
              RText(L.t("predictions.event.about"), .title20, weight: .heavy)
              Button { showRules = true } label: {
                VStack(alignment: .leading, spacing: 16) {
                  RText(description, .body17, token: .labelSecondary, numberOfLines: 4)
                  RText(L.t("predictions.event.show_rules"), .body17, weight: .bold)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
                  .background(RColor.fill, in: RoundedRectangle(cornerRadius: 20))
              }.buttonStyle(.pressAnimation(scaleTo: 0.95))
            }
          } else if store.isLoading {
            Skeleton { VStack(alignment: .leading, spacing: 16) { FakeText(width: 180, height: 20); FakeText(width: 120); FakeText(width: 220, height: 40) } }
              .frame(height: 100)
          } else if store.error != nil {
            VStack(spacing: 20) {
              RText(L.t("sports.event_error"), .body17, weight: .bold, token: .labelSecondary, align: .center)
              Button { Task { await store.load(eventId: eventId) } } label: {
                RText(L.t("sports.retry"), .body17, weight: .bold, token: .accent)
                  .frame(height: 44).padding(.horizontal, 20)
                  .rainbowBackground(.fillTertiary, in: RoundedRectangle(cornerRadius: 22))
              }
            }.frame(maxWidth: .infinity).padding(.vertical, 28)
          }
        }.padding(.horizontal, 24).padding(.top, 96).padding(.bottom, 24)
      }
      .background((colorScheme == .dark ? Color(hex: 0x0C060D) : RColor.surfaceSecondary).ignoresSafeArea())
      .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(L.t("perps.common.close")) { dismiss() } } }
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
        await store.load(eventId: eventId)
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
      .sheet(item: $selectedMarket, onDismiss: { initialTradeToken = nil }) { market in
        if let event = store.event {
          if let index = selectedOutcome {
            let ids = metadata.first { $0.id == market.id }?.tokenIDs ?? []
            PolymarketTradeSheet(market: market, event: event, outcomeIndex: index, tokenID: initialTradeToken ?? (index < ids.count ? ids[index] : nil))
          } else {
            PolymarketMarketSheet(market: market, event: event, metadata: metadata.first { $0.id == market.id })
          }
        }
      }
      .sheet(item: $selectedPosition, onDismiss: {
        Task { await positions.loadPositions(address: store.walletAddress) }
      }) { position in
        if position.redeemable {
          PolymarketRedeemPositionSheet(position: position)
        } else {
          PolymarketSellPositionSheet(position: position)
        }
      }
      .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PolymarketSellPositionsChanged"))) { notification in
        refreshPositionChange(notification)
      }
      .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PolymarketRedeemPositionsChanged"))) { notification in
        refreshPositionChange(notification)
      }
      .sheet(isPresented: $showRules) {
        if let description = store.event?.description { PolymarketMarketDescriptionSheet(description: description) }
      }
      .alert(L.t("sports.entry_error"), isPresented: $entryError) {
        Button(L.t("button.ok"), role: .cancel) {}
      }
    }
  }

  private func refreshPositionChange(_ notification: Notification) {
    guard let proxy = notification.object as? String,
          store.walletAddress?.caseInsensitiveCompare(proxy) == .orderedSame else { return }
    Task {
      async let refreshedPositions: Void = positions.loadPositions(address: proxy)
      async let balance: Void = store.refreshWithdrawalBalance(proxyAddress: proxy)
      _ = await (refreshedPositions, balance)
    }
  }

  private func sportsOverview(_ game: SportsGame) -> some View {
    VStack(alignment: .leading, spacing: 24) {
      if let competition {
        HStack(spacing: 8) {
          SportsImage(url: competition.imageUrl, size: 28, name: competition.name)
          RText(competition.name, .title20, weight: .bold)
        }
      }
      VStack(alignment: .leading, spacing: 16) {
        RText(game.participants.map { sportsParticipantName($0).display }.joined(separator: " \(L.t("predictions.sports.vs")) "), .heading26, weight: .heavy)
        if let volume = store.event?.volume ?? game.volumeUsd.flatMap(Double.init) {
          RText("\(volume.formatted(.currency(code: "USD").precision(.fractionLength(0)))) \(L.t("market_data.vol"))", .sub15, weight: .bold, token: .labelQuaternary)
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
                ForEach(Array(game.scoreColumns.enumerated()), id: \.offset) { _, score in
                  if let value = index == 0 ? score.first : score.second {
                    HStack(alignment: .top, spacing: 1) {
                      RText(String(value.value), .body17, weight: .bold)
                      if let tieBreak = value.tieBreak { RText(String(tieBreak), .tiny10, weight: .bold) }
                    }
                  }
                }
              }.frame(minHeight: 28)
            }
          }.padding(.horizontal, 16).padding(.vertical, 12)
            .background((colorScheme == .dark ? Color.white : Color.black).opacity(0.02), in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(RColor.separatorSecondary, lineWidth: 2))
        }
      }
    }
  }

  private func gameStatus(_ game: SportsGame) -> String {
    if game.interruption == "GAME_INTERRUPTION_DELAYED" { return L.t("sports.delayed") }
    if game.interruption == "GAME_INTERRUPTION_SUSPENDED" { return L.t("sports.suspended") }
    switch game.status {
    case "GAME_STATUS_LIVE": return L.t("sports.live")
    case "GAME_STATUS_ENDED": return L.t("sports.final")
    case "GAME_STATUS_CANCELLED": return L.t("sports.cancelled")
    case "GAME_STATUS_POSTPONED": return L.t("sports.postponed")
    default:
      guard let raw = game.startTime else { return "" }
      let formatter = ISO8601DateFormatter()
      let date = formatter.date(from: raw) ?? { formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return formatter.date(from: raw) }()
      return date?.formatted(date: .abbreviated, time: .shortened) ?? ""
    }
  }

  private func chartTokenIDs(_ event: PolymarketEvent) -> [String] {
    let markets = event.markets ?? []
    if markets.count == 1 { return metadata.first { $0.id == markets[0].id }?.tokenIDs ?? [] }
    return markets.filter { $0.closed != true }.compactMap { market in metadata.first { $0.id == market.id }?.tokenIDs.first }
  }

  private func markets(_ event: PolymarketEvent) -> some View {
    let markets = event.markets ?? []
    let active = markets.filter { $0.closed != true }
    let resolved = markets.filter { $0.closed == true }
    return VStack(alignment: .leading, spacing: 20) {
      RText(L.t("predictions.event.outcomes"), .title20, weight: .heavy)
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
    let price = index < market.prices.count ? Double(market.prices[index]) : nil
    let resolved = market.closed == true && price != nil && (price == 0 || price == 1)
    let ids = metadata.first { $0.id == market.id }?.tokenIDs ?? []
    return Button {
      selectedOutcome = single ? index : nil
      selectedMarket = market
    } label: {
      HStack(spacing: 12) {
        RText(title, .body17, weight: .bold, numberOfLines: 1)
        Spacer()
        if resolved {
          RText(L.t(price == 1 ? "predictions.outcomes.yes_badge" : "predictions.outcomes.no_badge"), .sub15, weight: .heavy, color: .white)
            .padding(.horizontal, 12).frame(height: 36)
            .background(price == 1 ? RColor.positive : RColor.negative, in: Capsule())
        } else if let price, price.isFinite, (0...1).contains(price) {
          RText("\(Int((price * 100).rounded()))%", .heading26, weight: .heavy, color: RColor.positive)
            .padding(.horizontal, 12).frame(height: 46)
            .background(RColor.positive.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
        }
      }.padding(.horizontal, 10).frame(height: 66)
        .background(RColor.fill.opacity(0.6), in: RoundedRectangle(cornerRadius: 24))
    }.disabled(resolved || (single && index >= ids.count)).buttonStyle(.pressAnimation(scaleTo: 0.95))
  }

  private func header(_ event: PolymarketEvent) -> some View {
    HStack(alignment: .top, spacing: 16) {
      VStack(alignment: .leading, spacing: 20) {
        RText(event.title, .heading30, weight: .heavy)
        if let volume = event.volume { RText("\(volume.formatted(.currency(code: "USD").precision(.fractionLength(0)))) \(L.t("market_data.vol"))", .caption13, weight: .bold, token: .labelSecondary) }
      }.frame(maxWidth: .infinity, alignment: .leading)
      AsyncImage(url: event.icon.flatMap(URL.init(string:))) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
        .frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 9))
    }
  }
}
