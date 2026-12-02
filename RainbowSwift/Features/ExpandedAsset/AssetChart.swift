// Port of src/features/charts/stores/tokenLineChartsStore.ts
import SwiftUI
import UIKit
struct AssetChart: View {
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.colorMode) private var colorMode
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @AppStorage(.nativeCurrency) private var currencyCode: String
  @State private var liveTokens = LiveTokenStore.shared
  private var quote: LiveTokenStore.Quote? { liveTokens.quote(for: "\(asset.address):\(asset.chainId)") }
  let asset: WalletAsset
  let accent: Color
  var candleChart: (Binding<Double?>, Binding<Double?>, Binding<Bool>, Binding<String>, Binding<Int>) -> AnyView
  var background: Color { colorScheme == .dark ? accent.interpolated(to: .black, t: 0.8) : .white }
  @State private var period: AssetChartPeriod = .day
  @State private var points: [ChartPoint] = []
  @State private var chartLoading = true
  @State private var selectedPoint: ChartPoint?
  @State private var chartChange: Double?
  @State private var stablecoinDomain: ClosedRange<Double>?
  @AppStorage(.showCandles) private var storedShowCandles: Bool
  @AppStorage(.candleResolution) private var candleResolution: String
  @State private var candleSnapSignal = 0
  @AppStorage(.experimental(.candlestickCharts)) private var experimentalCandles: Bool
  private var showCandles: Bool {
    (experimentalCandles || remoteConfig.bool("candlestick_charts_enabled")) && storedShowCandles
  }
  @State private var candlePrice: Double?
  @State private var candleChange: Double?
  @State private var candleInspecting = false

  private func updateChartChange() {
    guard let first = points.first?.value, first != 0,
          let last = selectedPoint?.value ?? points.last?.value, last != 0 else { return }
    chartChange = (last - first) / first * 100
  }
  @State private var candleTimeframe = "1H"

  private var fallbackPrice: Double? {
    asset.nativePrice.map { NSDecimalNumber(decimal: $0).doubleValue } ?? asset.priceUSD
  }

  private func updateStablecoinDomain() {
    let data = AssetChartLine(points: points).interpolated
    guard !data.isEmpty,
          Double(data.filter({ abs($0.value - 1) < 0.01 }).count) / Double(data.count) > 0.95,
          let low = data.map(\.value).min(), let high = data.map(\.value).max() else {
      stablecoinDomain = nil
      return
    }
    stablecoinDomain = low.rounded()...high.rounded()
  }

  var body: some View {
    chart
    .onAppear {
      chartChange = asset.relativeChange24h
      updateChartChange()
    }
    .onChange(of: points, initial: true) { _, _ in updateChartChange(); updateStablecoinDomain() }
    .onChange(of: selectedPoint) { _, _ in updateChartChange() }
    .task(id: "\(asset.id)-\(period.rawValue)-\(currencyCode)-\(scenePhase)-\(showCandles)") {
      guard scenePhase == .active, !showCandles else { return }
      selectedPoint = nil
      chartLoading = true
      while !Task.isCancelled {
        do {
          let result = try await AssetChartAPI.chart(asset: asset, period: period, currency: currencyCode)
          guard !Task.isCancelled else { return }
          if !result.isEmpty { points = result }
        } catch {
          guard !Task.isCancelled else { return }
          NSLog("Asset chart refresh failed: %@", String(describing: error))
        }
        chartLoading = false
        // RN useChartInfo.ts:43,61 refreshes the chart every 30 seconds.
        do { try await Task.sleep(for: .seconds(30)) } catch { return }
      }
    }
    .liveTokenSubscription(tokenId: "\(asset.address):\(asset.chainId)", route: .expandedAsset)
  }

  private var chart: some View {
    VStack(alignment: .leading, spacing: 28) {
      VStack(alignment: .leading, spacing: 20) {
        // Chart.tsx:91-104 uses a zero live-price fallback when metadata has no price.
        let price = (showCandles ? (candlePrice ?? quote?.value ?? fallbackPrice) : (selectedPoint?.value ?? quote?.value ?? fallbackPrice)) ?? 0
        AnimatedNumber(value: priceDisplay(price), type: .heading34, disabled: !showCandles && selectedPoint != nil,
                       easingMaskColor: background)
        HStack(spacing: 8) {
          HStack(spacing: 2) {
            let color: Color = (change ?? 0) > 0 ? RColor.Legacy.green : (change ?? 0) < 0 ? RColor.Legacy.red : RForeground.labelSecondary.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light))
            RText("↑", .title20, weight: .heavy, color: color)
              .rotationEffect(.degrees((change ?? 0) > 0 ? 0 : 180))
              .opacity(change == nil ? 0 : 1)
              .animation(.easeInOut(duration: 0.3), value: (change ?? 0) > 0)
            AnimatedNumber(value: change.map { String(format: "%.2f%%", abs($0)) } ?? " ", type: .title20,
                           color: color, disabled: !showCandles && selectedPoint != nil, tabularNumbers: true,
                           easingMaskColor: background)
          }
          if showCandles {
            RText(candleTimeframe, .sub15, weight: .bold, token: .labelQuaternary, numberOfLines: 1)
              .padding(.horizontal, 7)
              .frame(height: 24)
              .background(colorScheme == .dark ? RColor.Wallet.white08 : .clear, in: RoundedRectangle(cornerRadius: 10))
              .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(0.12), lineWidth: 2))
              .padding(.vertical, -6)
          } else {
            RText(selectedPoint.map { chartTimestamp($0.timestamp) } ?? period.description,
                  .title20, weight: .bold, token: .labelQuaternary, numberOfLines: 1)
          }
        }
      }
      .accessibilityIdentifier("expanded-state-header")
      .opacity(showCandles && candleInspecting ? 0 : 1)
      .scaleEffect(showCandles && candleInspecting ? 0.98 : 1)
      // Chart.tsx:213-218 uses buttonPressConfig.
      .animation(.timingCurve(0.25, 0.46, 0.45, 0.94, duration: 0.16), value: candleInspecting)
      // Chart.tsx:157-186 renders one selector below either chart with a 20pt gap.
      VStack(spacing: 20) {
        if showCandles {
          candleChart($candlePrice, $candleChange, $candleInspecting, $candleTimeframe, $candleSnapSignal)
            .padding(.top, 5)
        } else {
          AssetLineChart(points: points, color: accent, background: background,
                         valueFormatter: priceDisplay, emptyText: "􀋪  " + L.t("expanded_state.chart.no_chart_data"),
                         spinnerImage: "DiscoverSearchSpinner", selectedPoint: $selectedPoint,
                         loading: chartLoading && points.isEmpty, valueDomain: stablecoinDomain)
            .frame(height: 234)
            .padding(.top, 20)
            .padding(.bottom, 32)
        }
        if showCandles {
          TimeframeSelector(items: CandleResolution.allCases,
                            selected: CandleResolution(rawValue: candleResolution) ?? .hour,
                            label: { $0.label }, scrollable: true, accent: accent, background: background,
                            toggle: AnyView(chartTypeToggle)) { item in
            if item == (CandleResolution(rawValue: candleResolution) ?? .hour) { candleSnapSignal += 1 }
            else { candleResolution = item.rawValue }
          }
        } else {
          TimeframeSelector(items: AssetChartPeriod.allCases, selected: period,
                            label: { $0.label }, scrollable: false, accent: accent, background: background,
                            toggle: AnyView(chartTypeToggle)) { period = $0 }
        }
      }
      .padding(.horizontal, -24)
    }
  }

  private var chartTypeToggle: some View {
    Button {
      UIImpactFeedbackGenerator(style: .soft).impactOccurred()
      // TimeframeSelector.tsx:295-299 uses snappyMediumSpringConfig.
      withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 500, damping: 70)) {
        storedShowCandles.toggle()
      }
    } label: {
      HStack(spacing: 2) {
        candleIcon(color: RColor.negative, height: 8)
        candleIcon(color: RColor.positive, height: 10)
      }
      .frame(width: 34, height: 34)
      .background(accent.opacity(showCandles ? 0.08 : 0.04), in: Circle())
      .overlay(Circle().stroke(accent.opacity(colorScheme == .dark ? 0.08 : 0.04), lineWidth: 2))
    }
    .buttonStyle(ChartTypeToggleButtonStyle())
  }

  private func candleIcon(color: Color, height: CGFloat) -> some View {
    ZStack {
      Capsule().fill(color).frame(width: 1, height: height + 6)
      RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 5, height: height)
    }
  }

  private func chartTimestamp(_ timestamp: Double) -> String {
    let date = Date(timeIntervalSince1970: timestamp)
    let calendar = Calendar.current
    let is12Hour = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") == true
    let hour = calendar.component(.hour, from: date)
    let minute = calendar.component(.minute, from: date)
    let displayHour = is12Hour ? (hour % 12 == 0 ? 12 : hour % 12) : hour
    let time = String(format: "%02d:%02d", displayHour, minute) + (is12Hour ? (hour < 12 ? " AM" : " PM") : "")
    let day: String
    if calendar.isDateInToday(date) {
      day = L.t("time.today_caps")
    } else if calendar.isDateInYesterday(date) {
      day = L.t("time.yesterday_caps")
    } else {
      let month = L.t("expanded_state.chart.date.months.month_\(String(format: "%02d", calendar.component(.month, from: date) - 1))")
      let dateNumber = String(format: "%02d", calendar.component(.day, from: date))
      let year = calendar.component(.year, from: date)
      day = "\(month) \(dateNumber)" + (year == calendar.component(.year, from: Date()) ? "" : ", \(year)")
    }
    return "\(time) \(day)"
  }


  private func priceDisplay(_ price: Double) -> String {
    AmountFormatting.chartPrice(price, currency: NativeCurrency.all.first { $0.code == currencyCode } ?? .usd)
  }

  private var change: Double? {
    if showCandles { return candleChange ?? quote?.dayChange ?? asset.relativeChange24h }
    if selectedPoint == nil && period == .day { return quote?.dayChange ?? asset.relativeChange24h }
    if selectedPoint == nil && period == .hour { return quote?.hourChange ?? asset.relativeChange24h }
    return chartChange
  }
}

// TimeframeSelector.tsx:31-36,107-156,394-399,477-546.
struct TimeframeSelector<Item: Hashable>: View {
  @Environment(\.colorScheme) private var colorScheme
  let items: [Item]
  let selected: Item
  let label: (Item) -> String
  let scrollable: Bool
  let accent: Color
  let background: Color
  var toggle: AnyView? = nil
  let onSelect: (Item) -> Void

  var body: some View {
    GeometryReader { geometry in
      let rightInset: CGFloat = toggle == nil ? 28 : 74
      let pillWidth = scrollable ? 56 : max(0, (geometry.size.width - 28 - rightInset - CGFloat(items.count - 1) * 3) / CGFloat(items.count))
      ScrollViewReader { proxy in
        ScrollView(.horizontal, showsIndicators: false) {
          ZStack(alignment: .leading) {
            Capsule()
              .fill(accent.opacity(0.06))
              .overlay(Capsule().stroke(accent.opacity(colorScheme == .dark ? 0.06 : 0.03), lineWidth: 2))
              .frame(width: pillWidth, height: 34)
              .offset(x: CGFloat(items.firstIndex(of: selected) ?? 0) * (pillWidth + 3))
              .animation(.interpolatingSpring(mass: 0.8, stiffness: 500, damping: 70), value: selected)
            HStack(spacing: 3) {
              ForEach(items, id: \.self) { item in
                Button {
                  UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                  onSelect(item)
                } label: {
                  RText(label(item), .sub15, weight: item == selected ? .heavy : .bold,
                        resolvedColor: { mode, contextAccent in item == selected ? accent : RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) })
                    .frame(width: pillWidth, height: 34)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item == selected ? .isSelected : [])
                .id(item)
              }
            }
          }
        }
        .scrollIndicators(.hidden)
        .scrollDisabled(!scrollable)
        // TimeframeSelector.tsx:107-118,494: the scroll view spans the device; pills are inset by content padding.
        .contentMargins(.leading, 28, for: .scrollContent)
        .contentMargins(.trailing, rightInset, for: .scrollContent)
        .onAppear {
          // TimeframeSelector.tsx:394-398 centers against the full width, not the asymmetric content margins.
          if scrollable {
            let anchor = UnitPoint(x: 0.5 + (rightInset - 28) / 2 / max(geometry.size.width, 1), y: 0.5)
            proxy.scrollTo(selected, anchor: anchor)
          }
        }
      }
      // TimeframeSelector.tsx:127-146: background fades cover the insets; the right one swallows touches.
      .overlay(alignment: .leading) {
        if scrollable {
          LinearGradient(colors: [background, background.opacity(0)], startPoint: .leading, endPoint: .trailing)
            .frame(width: 28).allowsHitTesting(false)
        }
      }
      .overlay(alignment: .trailing) {
        if scrollable {
          LinearGradient(colors: [background.opacity(0), background], startPoint: .leading, endPoint: .trailing)
            .frame(width: rightInset).contentShape(Rectangle())
        }
      }
      .overlay(alignment: .trailing) {
        if let toggle { toggle.padding(.trailing, 28) }
      }
    }
    .frame(height: 34)
  }
}

private struct ChartTypeToggleButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.75 : 1)
      // TimeframeSelector.tsx:314-318 and animationConfigs.ts:62.
      .animation(.timingCurve(0.25, 0.46, 0.45, 0.94, duration: 0.16), value: configuration.isPressed)
  }
}
private enum AssetChartPeriod: String, CaseIterable, Identifiable {
  case hour, day, week, month, year
  var id: String { rawValue }
  var label: String {
    switch self { case .hour: return "1H"; case .day: return "1D"; case .week: return "1W"; case .month: return "1M"; case .year: return "1Y" }
  }
  var description: String {
    switch self {
    case .hour: return L.t("expanded_state.chart.past_timespan", ["formattedTimespan": "Hour"])
    case .day: return L.t("expanded_state.chart.today")
    case .week: return L.t("expanded_state.chart.past_timespan", ["formattedTimespan": "Week"])
    case .month: return L.t("expanded_state.chart.past_timespan", ["formattedTimespan": "Month"])
    case .year: return L.t("expanded_state.chart.past_timespan", ["formattedTimespan": "Year"])
    }
  }
}
private enum AssetChartAPI {
  private struct Envelope<T: Decodable>: Decodable { let data: Payload<T>?; struct Payload<U: Decodable>: Decodable { let token: U? } }
  private struct ChartToken: Decodable { let priceCharts: [String: ChartSeries?]? }
  private struct ChartSeries: Decodable { let points: [[Double]]? }

  static func chart(asset: WalletAsset, period: AssetChartPeriod, currency: String) async throws -> [ChartPoint] {
    let query = "query priceChart($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { priceCharts { \(period.rawValue) { points } } } }"
    let response: Envelope<ChartToken> = try await request(query: query, operation: "priceChart", address: asset.address, chainId: asset.chainId, currency: currency)
    var series = response.data?.token?.priceCharts?[period.rawValue] ?? nil
    if series?.points == nil, let mainnetAddress = asset.mainnetAddress {
      let fallback: Envelope<ChartToken> = try await request(query: query, operation: "priceChart", address: mainnetAddress, chainId: 1, currency: currency)
      series = fallback.data?.token?.priceCharts?[period.rawValue] ?? nil
    }
    return (series?.points ?? []).compactMap { pair in
      guard pair.count >= 2, pair[0].isFinite, pair[1].isFinite else { return nil }
      return ChartPoint(timestamp: pair[0], value: pair[1])
    }
  }
  private static func request<T: Decodable>(query: String, operation: String, address: String, chainId: Int, currency: String) async throws -> T {
    let request = try expandedAssetMetadataRequest(
      query: query, operation: operation,
      variables: ["address": address, "chainId": chainId, "currency": currency]
    )
    return try await decodeSuccessfulResponse(request)
  }
}

// getFetchRequester.ts:79-95 and buildGetQueryParams.ts:37-49 send metadata queries as GET.
func expandedAssetMetadataRequest(query: String, operation: String, variables: [String: Any]) throws -> URLRequest {
  guard var components = URLComponents(string: Env.metadataGraphQLURL) else { throw URLError(.badURL) }
  let variablesData = try JSONSerialization.data(withJSONObject: variables)
  components.queryItems = [
    URLQueryItem(name: "query", value: query),
    URLQueryItem(name: "variables", value: String(decoding: variablesData, as: UTF8.self)),
    URLQueryItem(name: "operationName", value: operation)
  ]
  guard let url = components.url else { throw URLError(.badURL) }
  var request = URLRequest(url: url)
  request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
  return request
}
