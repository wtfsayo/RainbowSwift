// Port of src/screens/expandedAssetSheet/ExpandedAssetSheet.tsx
// SheetContent: top 96, horizontal 24; name/logo gap 20; chart header gap 28,
// chart 286 (20 top + 234 plot + 32 bottom), timeframe gap 20; sections gap 28.
// Name: coin 44 with chain badge, gap 20, name 22 heavy. Balance: inset 16,
// radius 20, labels 15 bold, values 20 bold/heavy, icon 20, gaps 12/8.
// Footer: gradient 32, buttons height 48, horizontal inset 24, gap 12, bottom 12.
// Chart source: src/hooks/charts/useChartInfo.ts, metadata priceChart (30s refresh).
import SwiftUI

struct ExpandedAssetSheet: View {
  let asset: WalletAsset
  let onSend: () -> Void
  @Environment(\.colorScheme) private var colorScheme

  @State private var metadata: AssetSheetMetadata?
  @State private var marketOpen = true
  @State private var detailsOpen = true
  @State private var accent: Color = RColor.Legacy.blueGreyDark50


  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 32) {
        VStack(alignment: .leading, spacing: 20) {
          RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: accent, size: 44,
                          chainBadge: asset.chainId == 1 ? nil : asset.chainBadgeURL)
          RText(asset.name, .heading22, weight: .heavy, color: accent, numberOfLines: 2)
          AssetChart(asset: asset, accent: accent) { price, change, inspecting, timeframe in
            AnyView(AssetCandlestickChart(asset: asset, accent: accent,
                                         displayedPrice: price, displayedChange: change,
                                         isInspecting: inspecting, timeframeLabel: timeframe))
          }
        }
        VStack(alignment: .leading, spacing: 28) {
          balance
          Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
          marketSection
          Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
          detailsSection
        }
      }
      .padding(.horizontal, 24)
      .padding(.top, 96)
      .padding(.bottom, 32)
    }
    .scrollIndicators(.hidden)
    .background((colorScheme == .dark ? accent.interpolated(to: .black, t: 0.8) : .white).ignoresSafeArea())
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if metadata?.transferable == true {
        HStack {
          Spacer()
          Button(action: onSend) {
            RText("􀈟", RainbowType(size: 20, lineHeight: 24, tracking: 0, weight: .heavy),
                  color: RColor.surfacePrimary, align: .center)
              .frame(width: 48, height: 48)
              .background(accent, in: RoundedRectangle(cornerRadius: 16))
          }
          .buttonStyle(.pressAnimation())
          .accessibilityLabel(L.t("button.send"))
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .background(colorScheme == .dark ? accent.interpolated(to: .black, t: 0.8) : .white)
      }
    }
    .task { metadata = try? await AssetSheetAPI.metadata(asset: asset) }
    .task(id: asset.id) { accent = await AssetColor.color(for: asset) }
  }


  private var balance: some View {
    VStack(spacing: 12) {
      HStack {
        RText(L.t("expanded_state.asset.balance"), .sub15, weight: .bold, color: RColor.labelTertiary)
        Spacer()
        RText(L.t("expanded_state.asset.value"), .sub15, weight: .bold, color: RColor.labelTertiary)
      }
      HStack(spacing: 8) {
        RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: accent, size: 20)
        RText(asset.balanceDisplay, .title20, weight: .bold, color: accent, numberOfLines: 1)
        Spacer(minLength: 0)
        RText(asset.nativeDisplay, .title20, weight: .heavy, align: .trailing)
      }
    }
    .padding(16)
    .background(accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
    .overlay(RoundedRectangle(cornerRadius: 20).stroke(accent.opacity(0.06), lineWidth: 1))
  }

  private var marketSection: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionHeader(L.t("expanded_state.sections.market_stats.title"), isOpen: $marketOpen)
      if marketOpen, let metadata {
        VStack(spacing: 16) {
          if let value = metadata.marketCap?.value { stat(L.t("expanded_state.sections.market_stats.market_cap"), value: value, currency: true) }
          if let value = metadata.volume1d?.value { stat(L.t("expanded_state.sections.market_stats.volume_24_hours"), value: value, currency: true) }
          if let value = metadata.fullyDilutedValuation?.value { stat(L.t("expanded_state.sections.market_stats.fully_diluted_valuation"), value: value, currency: true) }
          if let value = metadata.circulatingSupply?.value { stat(L.t("expanded_state.sections.market_stats.circulating_supply"), value: value, currency: false) }
          if let value = metadata.totalSupply?.value { stat("Total Supply", value: value, currency: false) }
        }
      }
    }
  }

  private var detailsSection: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionHeader(L.t("expanded_state.sections.details.title"), isOpen: $detailsOpen)
      if detailsOpen {
        if let description = metadata?.description, !description.isEmpty {
          RText(description, .body17, color: RColor.labelTertiary)
        }
        if let network = asset.chainName, !network.isEmpty {
          HStack {
            RText(L.t("network_selector.network"), .body17Semibold, color: accent)
            Spacer()
            RText(network, .body17Semibold, color: RColor.labelTertiary)
          }
        }
      }
    }
  }

  private func sectionHeader(_ title: String, isOpen: Binding<Bool>) -> some View {
    Button { isOpen.wrappedValue.toggle() } label: {
      HStack {
        RText(title, .body17, weight: .heavy)
        Spacer()
        Image(systemName: isOpen.wrappedValue ? "chevron.up" : "chevron.down")
          .font(.system(size: 13, weight: .bold)).foregroundStyle(RColor.labelTertiary)
      }.contentShape(Rectangle())
    }.buttonStyle(.pressAnimation(scaleTo: 0.96))
  }

  private func stat(_ title: String, value: Double, currency: Bool) -> some View {
    HStack {
      RText(title, .sub15, weight: .bold, color: RColor.labelTertiary)
      Spacer()
      RText((currency ? "$" : "") + AmountFormatting.significantDigits(Decimal(value)), .sub15, weight: .bold)
    }
  }
}


private struct AssetSheetMetadata: Decodable {
  let description: String?
  let transferable: Bool?
  let marketCap: FlexibleNumber?
  let volume1d: FlexibleNumber?
  let fullyDilutedValuation: FlexibleNumber?
  let circulatingSupply: FlexibleNumber?
  let totalSupply: FlexibleNumber?
}

private struct FlexibleNumber: Decodable {
  let value: Double
  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if let number = try? container.decode(Double.self) { value = number }
    else if let number = Double(try container.decode(String.self)) { value = number }
    else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid number") }
  }
}

private enum AssetSheetAPI {
  private struct Envelope<T: Decodable>: Decodable { let data: Payload<T>?; struct Payload<U: Decodable>: Decodable { let token: U? } }

  static func metadata(asset: WalletAsset) async throws -> AssetSheetMetadata? {
    let query = "query tokenMetadata($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { description transferable marketCap volume1d fullyDilutedValuation circulatingSupply totalSupply } }"
    let response: Envelope<AssetSheetMetadata> = try await request(query: query, operation: "tokenMetadata", asset: asset)
    return response.data?.token
  }

  private static func request<T: Decodable>(query: String, operation: String, asset: WalletAsset) async throws -> T {
    guard let url = URL(string: Env.metadataGraphQLURL) else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": query, "operationName": operation,
      "variables": ["address": asset.address, "chainId": asset.chainId, "currency": "USD"]
    ])
    return try await decodeSuccessfulResponse(request)
  }
}
private enum CandleResolution: String, CaseIterable {
  case minute = "RESOLUTION_1_MIN", fiveMinutes = "RESOLUTION_5_MIN", fifteenMinutes = "RESOLUTION_15_MIN"
  case hour = "RESOLUTION_60_MIN", fourHours = "RESOLUTION_4_HR", twelveHours = "RESOLUTION_12_HR"
  case day = "RESOLUTION_1_DAY", week = "RESOLUTION_7_DAY"
  var label: String {
    switch self {
    case .minute: "1M"
    case .fiveMinutes: "5M"
    case .fifteenMinutes: "15M"
    case .hour: "1H"
    case .fourHours: "4H"
    case .twelveHours: "12H"
    case .day: "1D"
    case .week: "1W"
    }
  }
}
private struct CandleResponse: Decodable {
  struct Payload: Decodable { let c, h, l, o, t, v: [String] }
  struct Result: Decodable { let payload: Payload }
  struct Metadata: Decodable { let count: Int }
  let result: Result
  let metadata: Metadata
  var count: Int { metadata.count }
  var bars: [ChartCandle] {
    let p = result.payload
    let length = [p.c.count, p.h.count, p.l.count, p.o.count, p.t.count, p.v.count].min() ?? 0
    let fractional = ISO8601DateFormatter(); fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let standard = ISO8601DateFormatter()
    return (0..<length).compactMap { index in
      guard let date = fractional.date(from: p.t[index]) ?? standard.date(from: p.t[index]),
            let open = Double(p.o[index]), let high = Double(p.h[index]), let low = Double(p.l[index]),
            let close = Double(p.c[index]), let volume = Double(p.v[index]),
            [open, high, low, close, volume].allSatisfy(\.isFinite) else { return nil }
      return ChartCandle(date: date, open: open, high: high, low: low, close: close, volume: volume)
    }.sorted { $0.date < $1.date }
  }
}

private struct AssetCandlestickChart: View {
  let asset: WalletAsset
  @Environment(\.colorScheme) private var colorScheme
  let accent: Color
  @Binding var displayedPrice: Double?
  @Binding var displayedChange: Double?
  @Binding var isInspecting: Bool
  @Binding var timeframeLabel: String
  @State private var resolution: CandleResolution = .hour
  @State private var candles: [ChartCandle] = []
  @State private var loading = true
  @State private var failed = false
  @State private var historyFailed = false
  @State private var refreshFailed = false
  @State private var hasHistory = true
  @State private var loadingHistory = false
  @State private var retry = 0

  var body: some View {
    VStack(spacing: 0) {
      CandlestickChart(candles: candles, symbol: asset.symbol, accent: accent,
                       background: colorScheme == .dark ? accent.interpolated(to: .black, t: 0.8) : .white,
                       loading: loading, failed: failed, historyFailed: historyFailed,
                       refreshFailed: refreshFailed, onRetry: { retry += 1 },
                       onLoadHistory: { Task { await loadHistory() } },
                       displayedPrice: $displayedPrice, displayedChange: $displayedChange,
                       isInspecting: $isInspecting, timeframeLabel: $timeframeLabel)
        .id(resolution)
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 4) {
          ForEach(CandleResolution.allCases, id: \.self) { item in
            Button { resolution = item } label: {
              Text(item.label).font(.system(size: 13, weight: .bold))
                .foregroundStyle(item == resolution ? accent : accent.opacity(0.5))
                .frame(minWidth: 44, minHeight: 44)
                .background(item == resolution ? accent.opacity(0.12) : .clear, in: Capsule())
            }
            .accessibilityAddTraits(item == resolution ? .isSelected : [])
          }
        }
      }
    }
    .onChange(of: resolution, initial: true) { _, value in timeframeLabel = value.label }
    .task(id: "\(asset.id):\(resolution.rawValue):\(retry)") {
      let requested = resolution
      loading = true; failed = false; candles = []; hasHistory = true
      historyFailed = false; refreshFailed = false
      do {
        let response = try await fetch(requested, count: 200)
        guard !Task.isCancelled, requested == resolution else { return }
        candles = response.bars
        hasHistory = response.count >= 200
        loading = false
      } catch {
        guard !Task.isCancelled, requested == resolution else { return }
        loading = false; failed = true
      }
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(5)) } catch { break }
        do {
          let response = try await fetch(requested, count: 200)
          guard !Task.isCancelled, requested == resolution else { return }
          merge(response.bars)
          refreshFailed = false
          if !candles.isEmpty { failed = false; loading = false }
        } catch {
          guard !Task.isCancelled, requested == resolution else { return }
          refreshFailed = true
        }
      }
    }
  }

  @MainActor private func loadHistory() async {
    guard !loadingHistory, hasHistory, let first = candles.first, candles.count < 5000 else { return }
    loadingHistory = true
    defer { loadingHistory = false }
    let requested = resolution
    do {
      let response = try await fetch(requested, count: 500, start: first.date.timeIntervalSince1970)
      guard requested == resolution else { return }
      let previous = candles.first?.date
      merge(response.bars)
      historyFailed = false
      hasHistory = response.count >= 500 && candles.first?.date != previous
    } catch {
      if requested == resolution { historyFailed = true }
    }
  }

  private func merge(_ incoming: [ChartCandle]) {
    var byDate = Dictionary(candles.map { ($0.date, $0) }, uniquingKeysWith: { _, new in new })
    for candle in incoming { byDate[candle.date] = candle }
    candles = byDate.values.sorted { $0.date < $1.date }
  }

  private func fetch(_ resolution: CandleResolution, count: Int, start: TimeInterval? = nil) async throws -> CandleResponse {
    var query = [URLQueryItem(name: "currency", value: "usd"),
                 URLQueryItem(name: "requested_candles", value: String(count)),
                 URLQueryItem(name: "resolution", value: resolution.rawValue),
                 URLQueryItem(name: "token_id", value: "\(asset.address):\(asset.chainId)")]
    if let start { query.append(URLQueryItem(name: "start_time", value: String(Int(start)))) }
    return try await PlatformClient().get("/tokens/charts/GetCandleChart", query: query)
  }
}
