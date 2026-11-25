// Port of src/features/polymarket/screens/polymarket-event-screen/PolymarketEventScreen.tsx
// EventSheet: horizontal padding 24, top 96, section gap 28.
//   header: title 30 heavy, gap 16, icon 64 radius 9, volume 15 bold
//   chart + timeframe; outcomes: row height 66 radius 24 gap 8
//   separator 1; about: title 20 heavy, rules card; loading/error.
import SwiftUI

struct PolymarketEventScreen: View {
  let eventId: String
  var game: SportsGame? = nil
  var competition: SportsScope? = nil
  @State private var store = PolymarketStore()
  @State private var metadata: [PolymarketMarketMetadata] = []
  @State private var selectedMarket: PolymarketMarket?
  @State private var selectedOutcome: Int?
  @State private var showRules = false
  @State private var showAll = false
  @State private var showResolved = false
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 28) {
          if let game {
            SportsGameCard(game: game, competition: competition)
          }
          if let event = store.event {
            if event.closed == true {
              RText("MARKET RESOLVED", .caption13, weight: .heavy, color: RColor.labelSecondary)
            }
            if game == nil { header(event) }
            if event.closed != true && game == nil {
              PolymarketHistoryChart(tokenIDs: chartTokenIDs(event))
            }
            markets(event)
            Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
            if let description = event.description, !description.isEmpty {
              RText("About", .title20, weight: .heavy)
              Button { showRules = true } label: {
                VStack(alignment: .leading, spacing: 16) {
                  RText(description, .body17, color: RColor.labelSecondary, numberOfLines: 4)
                  RText("Show Rules", .body17, weight: .bold)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
                  .background(RColor.fill, in: RoundedRectangle(cornerRadius: 20))
              }.buttonStyle(.pressAnimation(scaleTo: 0.95))
            }
          } else if store.isLoading {
            Skeleton { VStack(alignment: .leading, spacing: 16) { FakeText(width: 180, height: 20); FakeText(width: 120); FakeText(width: 220, height: 40) } }
              .frame(height: 100)
          } else if store.error != nil {
            VStack(spacing: 20) {
              RText("Couldn’t load event", .body17, weight: .bold, color: RColor.labelSecondary, align: .center)
              Button("Retry") { Task { await store.load(eventId: eventId) } }
                .frame(height: 44).padding(.horizontal, 20)
                .background(RColor.fill, in: RoundedRectangle(cornerRadius: 22))
            }.frame(maxWidth: .infinity).padding(.vertical, 28)
          }
        }.padding(.horizontal, 24).padding(.top, 96).padding(.bottom, 24)
      }
      .background(RColor.surfacePrimary.ignoresSafeArea())
      .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } } }
      .task {
        async let extra = try? PolymarketMarketAPI.metadata(eventID: eventId)
        await store.load(eventId: eventId)
        metadata = await extra ?? []
      }
      .sheet(item: $selectedMarket) { market in
        if let event = store.event {
          if let index = selectedOutcome {
            let ids = metadata.first { $0.id == market.id }?.tokenIDs ?? []
            PolymarketTradeSheet(market: market, event: event, outcomeIndex: index, tokenID: index < ids.count ? ids[index] : nil)
          } else {
            PolymarketMarketSheet(market: market, event: event, metadata: metadata.first { $0.id == market.id })
          }
        }
      }
      .sheet(isPresented: $showRules) {
        if let description = store.event?.description { PolymarketMarketDescriptionSheet(description: description) }
      }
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
      RText("Outcomes", .title20, weight: .heavy)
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
            Button(showAll ? "Show Less" : "Show More") { showAll.toggle() }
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
              Button(showResolved ? "Hide Resolved \(resolved.count)" : "Show Resolved \(resolved.count)") { showResolved.toggle() }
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
          RText(price == 1 ? "Yes" : "No", .sub15, weight: .heavy, color: .white)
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
        if let volume = event.volume { RText("\(volume.formatted(.currency(code: "USD").precision(.fractionLength(0)))) Vol.", .caption13, weight: .bold, color: RColor.labelSecondary) }
      }.frame(maxWidth: .infinity, alignment: .leading)
      AsyncImage(url: event.icon.flatMap(URL.init(string:))) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
        .frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 9))
    }
  }
}
