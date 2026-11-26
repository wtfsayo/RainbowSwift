// Port of src/features/polymarket/screens/polymarket-market-sheet/PolymarketMarketSheet.tsx
// PanelSheet: padding 24, top 33; header image 52 radius 12, gap 16;
// separator 1; chart; timeframe selector; outcomes gap 12, height 56 radius 28.
// Rules: top 40, horizontal 24, title 26, gap 28, bottom 44, max height 72.5%.
// Place Bet: horizontal 32, top 43, title 26, gap 28; submit height 48.
import SwiftUI

struct PolymarketMarketMetadata: Decodable {
  let id: String
  let clobTokenIds: String?
  let sportsMarketType: String?
  let icon: String?
  var tokenIDs: [String] {
    guard let data = clobTokenIds?.data(using: .utf8) else { return [] }
    return (try? JSONDecoder().decode([String].self, from: data)) ?? []
  }
}

private struct MarketMetadataEvent: Decodable { let markets: [PolymarketMarketMetadata]? }
struct PolymarketPricePoint: Decodable { let t: Double; let p: Double }
private struct PriceHistory: Decodable { let history: [PolymarketPricePoint] }
struct PolymarketOrderBook: Decodable {
  struct Level: Decodable { let price: String; let size: String }
  let bids: [Level]
  let asks: [Level]
}

enum PolymarketMarketAPI {
  static func metadata(eventID: String) async throws -> [PolymarketMarketMetadata] {
    var components = URLComponents(string: "https://gamma-api.polymarket.com")!
    components.path = "/events/" + eventID
    guard let url = components.url else { throw URLError(.badURL) }
    return try await fetch(MarketMetadataEvent.self, url: url).markets ?? []
  }
  static func history(tokenID: String, interval: String, fidelity: Int) async throws -> [PolymarketPricePoint] {
    var components = URLComponents(string: "https://clob.polymarket.com/prices-history")!
    components.queryItems = [URLQueryItem(name: "market", value: tokenID), URLQueryItem(name: "interval", value: interval), URLQueryItem(name: "fidelity", value: String(fidelity))]
    guard let url = components.url else { throw URLError(.badURL) }
    return try await fetch(PriceHistory.self, url: url).history
  }
  static func book(tokenID: String) async throws -> PolymarketOrderBook {
    var components = URLComponents(string: "https://clob.polymarket.com/book")!
    components.queryItems = [URLQueryItem(name: "token_id", value: tokenID)]
    guard let url = components.url else { throw URLError(.badURL) }
    return try await fetch(PolymarketOrderBook.self, url: url)
  }
  private static func fetch<T: Decodable>(_ type: T.Type, url: URL) async throws -> T {
    let (data, response) = try await URLSession.shared.data(from: url)
    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else { throw URLError(.badServerResponse) }
    return try JSONDecoder().decode(type, from: data)
  }
}

struct PolymarketHistoryChart: View {
  let tokenIDs: [String]
  var labels: [String] = []
  @State private var interval = "1d"
  @State private var series: [[PolymarketPricePoint]] = []
  @State private var loading = true
  @State private var chartError: String?
  private let intervals: [(String, String, Int)] = [("1h", "1H", 1), ("6h", "6H", 5), ("1d", "1D", 15), ("1w", "1W", 60), ("1m", "1M", 240), ("max", "MAX", 1440)]
  private let colors: [Color] = [Color(hex: 0x8BCAF2), Color(hex: 0xDC5CEA), Color(hex: 0x3666F4)]
  var body: some View {
    VStack(spacing: 8) {
      let points = series.flatMap { $0 }.filter { $0.t.isFinite && $0.p.isFinite }
      if let minT = points.map(\.t).min(), let maxT = points.map(\.t).max(), maxT > minT {
        MultiSeriesLineChart(series: series.enumerated().map { index, line in
          ChartSeries(points: line.filter { $0.t.isFinite && $0.p.isFinite }
            .sorted { $0.t < $1.t }
            .map { ChartPoint(timestamp: $0.t, value: min(1, max(0, $0.p))) },
            color: colors[index % colors.count],
            label: index < labels.count ? labels[index] : nil)
        })
        .frame(height: 272)
        .accessibilityLabel("Prediction market price history")
      } else if loading {
        ProgressView().frame(maxWidth: .infinity).frame(height: 272)
      } else {
        RText(chartError ?? "􀋪  " + L.t("expanded_state.chart.no_chart_data"), .body17, weight: .heavy, token: .labelQuaternary)
          .frame(maxWidth: .infinity).frame(height: 272)
      }
      HStack {
        ForEach(intervals, id: \.0) { item in
          Button { interval = item.0 } label: {
            RText(item.1, .caption13, weight: .bold, resolvedColor: { [self] mode, contextAccent in interval == item.0 ? RForeground.label.resolve(mode: mode, accent: contextAccent) : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
              .frame(maxWidth: .infinity).frame(height: 36)
              .background(interval == item.0 ? RColor.fill : Color.clear, in: Capsule())
          }.buttonStyle(.pressAnimation())
        }
      }
    }
    .task(id: tokenIDs.joined(separator: ",") + interval) {
      loading = true
      chartError = nil
      series = []
      let fidelity = intervals.first { $0.0 == interval }?.2 ?? 15
      let ids = Array(tokenIDs.prefix(3))
      var loaded: [[PolymarketPricePoint]] = []
      for id in ids {
        guard !Task.isCancelled else { return }
        do {
          loaded.append(try await PolymarketMarketAPI.history(tokenID: id, interval: interval, fidelity: fidelity))
        } catch {
          guard !Task.isCancelled else { return }
          chartError = error.localizedDescription
          loaded.append([])
        }
      }
      guard !Task.isCancelled else { return }
      series = loaded
      loading = false
    }
  }
}

struct PolymarketMarketSheet: View {
  let market: PolymarketMarket
  let event: PolymarketEvent
  let metadata: PolymarketMarketMetadata?
  @State private var selectedOutcome: Int?
  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      HStack(alignment: .top, spacing: 16) {
        AsyncImage(url: metadata?.icon.flatMap(URL.init(string:))) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
          .frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 12))
        VStack(alignment: .leading, spacing: 12) {
          RText(event.title, .sub15, weight: .bold, token: .labelTertiary, numberOfLines: 1)
          RText(market.groupItemTitle ?? market.question, (market.groupItemTitle?.count ?? 0) > 20 ? .heading22 : .heading26, weight: .heavy)
        }
      }
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
      PolymarketHistoryChart(tokenIDs: metadata?.tokenIDs ?? [], labels: market.outcomeNames)
      VStack(spacing: 12) {
        ForEach(Array(market.outcomeNames.enumerated()), id: \.offset) { index, outcome in
          let color: Color = index == 0 ? RColor.positive : RColor.negative
          Button { selectedOutcome = index } label: {
            HStack {
              RText(L.t("predictions.market.buy_outcome", ["outcome": outcome]), .heading22, weight: .heavy, color: color)
              Spacer()
              if index < market.prices.count, let price = Double(market.prices[index]), price.isFinite {
                RText("\(Int((price * 100).rounded()))%", .heading22, weight: .heavy, color: color)
              }
            }.padding(.horizontal, 24).frame(height: 56).background(color.opacity(0.16), in: Capsule())
          }.disabled(index >= (metadata?.tokenIDs.count ?? 0)).buttonStyle(.pressAnimation())
        }
      }.padding(.top, 4)
    }
    .padding(.horizontal, 24).padding(.top, 33).padding(.bottom, 24)
    .background(RColor.surfacePrimary.ignoresSafeArea())
    .sheet(isPresented: Binding(get: { selectedOutcome != nil }, set: { if !$0 { selectedOutcome = nil } })) {
      if let index = selectedOutcome { PolymarketTradeSheet(market: market, event: event, outcomeIndex: index, tokenID: metadata?.tokenIDs[index]) }
    }
  }
}

struct PolymarketTradeSheet: View {
  let market: PolymarketMarket
  let event: PolymarketEvent
  let outcomeIndex: Int
  let tokenID: String?
  @State private var amount = ""
  @State private var book: PolymarketOrderBook?
  var body: some View {
    VStack(alignment: .leading, spacing: 28) {
      RText(L.t("predictions.new_position.title"), .heading26, weight: .heavy)
      VStack(alignment: .leading, spacing: 12) {
        VStack(alignment: .leading, spacing: 12) {
          RText(event.title, .sub15, token: .labelSecondary)
          RText(market.outcomeNames[outcomeIndex], .body17, weight: .bold)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(20).background(RColor.fill, in: RoundedRectangle(cornerRadius: 26))
        VStack(alignment: .leading, spacing: 20) {
          RText(L.t("predictions.new_position.amount"), .sub15, weight: .bold, token: .labelSecondary)
          TextField("$0", text: $amount).keyboardType(.decimalPad).font(.custom(RainbowWeight.heavy.rawValue, size: 34)).accessibilityLabel("Amount in dollars")
        }.frame(maxWidth: .infinity, alignment: .leading).padding(20).background(RColor.fill, in: RoundedRectangle(cornerRadius: 28))
      }
      VStack(spacing: 24) {
        summary(L.t("predictions.new_position.spread"), spread)
        summary(L.t("predictions.new_position.average_price"), "—")
        summary(L.t("predictions.new_position.to_win"), "—")
      }.padding(.horizontal, 16)
      RText(L.t("predictions.new_position.hold_to_place_bet"), .title20, weight: .black, token: .labelTertiary)
        .frame(maxWidth: .infinity).frame(height: 48).background(RColor.fill, in: Capsule())
        .accessibilityAddTraits(.isButton)
    }.padding(.horizontal, 32).padding(.top, 43).padding(.bottom, 24)
      .background(RColor.surfacePrimary.ignoresSafeArea())
      .task(id: tokenID) { if let tokenID { book = try? await PolymarketMarketAPI.book(tokenID: tokenID) } }
  }
  private var spread: String {
    guard let book, let bid = book.bids.compactMap({ Double($0.price) }).max(), let ask = book.asks.compactMap({ Double($0.price) }).min(), bid.isFinite, ask.isFinite else { return "—" }
    return "\(((ask - bid) * 100).formatted(.number.precision(.fractionLength(0...1))))¢"
  }
  private func summary(_ label: String, _ value: String) -> some View {
    HStack { RText(label, .sub15, weight: .semibold, token: .labelTertiary); Spacer(); RText(value, .body17, weight: .bold) }
  }
}

struct PolymarketMarketDescriptionSheet: View {
  let description: String
  var body: some View {
    VStack(alignment: .leading, spacing: 28) {
      RText(L.t("predictions.event.rules"), .heading26, weight: .heavy)
      ScrollView {
        Text((try? AttributedString(markdown: description)) ?? AttributedString(description))
          .font(.custom(RainbowWeight.medium.rawValue, size: 20)).foregroundStyle(RColor.labelSecondary)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    }.padding(.horizontal, 24).padding(.top, 40).padding(.bottom, 44)
      .frame(maxHeight: UIScreen.main.bounds.height * 0.725)
      .background(RColor.surfacePrimaryElevated.ignoresSafeArea())
  }
}

struct PolymarketExplainSheet: View {
  @Environment(\.dismiss) private var dismiss
  @State private var step = 0
  private var titles: [String] {
    (1...3).map { L.t("predictions.explain_sheet.steps.step_\($0).title") }
  }
  private var subtitles: [String] {
    (1...3).map { L.t("predictions.explain_sheet.steps.step_\($0).subtitle_parts.0") }
  }
  var body: some View {
    VStack(spacing: 24) {
      RText(L.t("predictions.explain_sheet.title"), .title20, weight: .black)
      Image("PolymarketExplainer\(step + 1)")
        .resizable().scaledToFit().frame(width: 332, height: 280)
      RText(titles[step], .heading34, weight: .heavy, align: .center)
      RText(subtitles[step], RainbowType(size: 17, lineHeight: 23, tracking: 0.37, weight: .medium), token: .labelTertiary, align: .center)
        .padding(.horizontal, step == 0 ? 20 : 0)
      Spacer()
      HStack(spacing: 6) { ForEach(0..<3) { index in Circle().fill(index == step ? RColor.label : RColor.labelTertiary).frame(width: 6, height: 6) } }
      Button(L.t(step == 2 ? "predictions.explain_sheet.get_started" : "predictions.explain_sheet.next")) { if step == 2 { dismiss() } else { step += 1 } }
        .font(.custom(RainbowWeight.heavy.rawValue, size: 20)).frame(maxWidth: .infinity).frame(height: 56)
        .background(RColor.fill, in: Capsule()).buttonStyle(.pressAnimation())
    }.padding(24).frame(height: 625).frame(maxWidth: .infinity)
      .background {
        ZStack {
          Color.black
          LinearGradient(colors: [.white.opacity(0.08), .clear], startPoint: .top, endPoint: .bottom)
        }.ignoresSafeArea()
      }
      .environment(\.colorScheme, .dark)
      .rainbowColorMode(.dark)
  }
}
