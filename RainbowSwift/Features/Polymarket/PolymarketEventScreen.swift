// Port of src/features/polymarket/screens/polymarket-event-screen/PolymarketEventScreen.tsx
// EventSheet: dark background, scrollable content
//   event header: title 30pt heavy, gap 16, icon 64 radius 9, volume
//   active markets and outcomes; separator 1; about section
//   loading: market-row skeleton; error: 17pt bold, retry height 44 radius 22
import SwiftUI

struct PolymarketEventScreen: View {
  let eventId: String
  var game: SportsGame? = nil
  var competition: SportsScope? = nil
  @State private var store = PolymarketStore()
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          if let game {
            SportsGameCard(game: game, competition: competition)
          }
          if let event = store.event {
            if game == nil { header(event) }
            ForEach((event.markets ?? []).filter { $0.active != false }) { market in
              VStack(alignment: .leading, spacing: 12) {
                RText(market.groupItemTitle?.isEmpty == false ? market.groupItemTitle! : market.question, .body17, weight: .bold)
                HStack(spacing: 8) {
                  ForEach(Array(market.outcomeNames.enumerated()), id: \.offset) { index, name in
                    VStack(spacing: 4) {
                      RText(name, .caption13, weight: .bold)
                      if index < market.prices.count, let price = Double(market.prices[index]), price.isFinite, (0...1).contains(price) {
                        RText("\(Int((price * 100).rounded()))%", .caption13, weight: .bold)
                      }
                    }
                    .frame(maxWidth: .infinity).frame(height: 48)
                    .background(RColor.fill, in: RoundedRectangle(cornerRadius: 14))
                  }
                }
              }
            }
            Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
            if let description = event.description, !description.isEmpty {
              RText("About", .heading22, weight: .heavy)
              RText(description, .sub15, color: RColor.labelSecondary)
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
        }.padding(20)
      }
      .background(RColor.surfacePrimary.ignoresSafeArea())
      .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } } }
      .task { await store.load(eventId: eventId) }
    }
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
