// Port of src/components/cards/EthCard.tsx, components/value-chart/ExtremeLabels.tsx,
// react-native-animated-charts/src/charts/linear/{ChartPathProvider,ChartPath,ChartDot}.tsx,
// hooks/charts/useChartThrottledPoints.ts, helpers/formatAssetPrice.ts and
// resources/assets/externalAssetsQuery.ts.
//
// GenericCard stretch (inset 20, radius 24, shadow 18, press scale .96)
// └─ Stack gap 41
//    ├─ Stack gap 12; header Bleed top 4
//    │  ├─ row: ChainImage 20, gap 6, Ethereum 17 heavy; right arrow 13 heavy,
//    │  │  change 17 bold and "today" 13 bold, green #3ECF5B / red #FF584D
//    │  └─ price 26 heavy, white
//    ├─ chart width card content, height 80; path width - 32, white stroke 4,
//    │  end dot 10, pulse to 4x / 1250ms / delay 750ms; min/max 13 bold white 80%,
//    │  bottom/top -25; loading spinner 30 then no-data message after 20 seconds
//    └─ buy button height 36, radius 99, white 10%, 15 bold, press scale .92
// Loading: skeleton 20x20, 100x12, 110x12, 130x18 and full-width x36.
// ChainImage.tsx:63-69,103-110.
// The loaded card's cap-height layout is 284.3 points including card padding.

import SwiftUI
import Observation

struct EthChartPoint {
  let x: Double
  let y: Double
}

struct EthCard: View {
  let price: Double?
  /// CoinGecko's percentage units, e.g. 1.25 means 1.25%.
  let priceChange24h: Double?
  let chartPoints: [EthChartPoint]
  var accent: Color = .blue50
  var chainBadgeURL: URL?
  var addCashEnabled = true
  var isCashEnabled = false
  var onPressAsset: () -> Void = {}
  let onPressBuy: () -> Void

  @Environment(\.colorScheme) private var colorScheme
  @State private var noChartData = false
  private var loadedPrice: Bool { price != nil && priceChange24h != nil }
  private var loadedChart: Bool { loadedPrice && !chartPoints.isEmpty }
  private var negative: Bool { (priceChange24h ?? 0) < 0 }
  private var changeColor: Color { negative ? RColor.Legacy.red : RColor.Legacy.green }
  private var chartColor: Color { colorScheme == .dark ? .white : RColor.Legacy.dark }

  var body: some View {
    GenericCard(type: .stretch, onPress: nil) {
      VStack(alignment: .leading, spacing: 41) {
        VStack(alignment: .leading, spacing: 12) {
          HStack(alignment: .center, spacing: 0) {
            HStack(spacing: 6) {
              if loadedPrice {
                EthChainBadge(url: chainBadgeURL)
                RText("Ethereum", .body17, weight: .heavy, color: chartColor)
              } else {
                EthSkeleton(width: 20, height: 20)
                EthSkeleton(width: 100, height: 12)
              }
            }
            Spacer(minLength: 0)
            if let change = priceChange24h, loadedPrice {
              HStack(alignment: .bottom, spacing: 0) {
                HStack(alignment: .center, spacing: 0) {
                  RText(negative ? "\u{100129}" : "\u{100128}", .caption13, weight: .heavy, color: changeColor)
                  RText("\(Self.formatChange(abs(change)))% ", .body17, weight: .bold, color: changeColor)
                }
                RText(L.t("cards.eth.today"), .caption13, weight: .bold, color: changeColor)
              }
            } else {
              EthSkeleton(width: 110, height: 12)
            }
          }
          .padding(.top, -4)
          if let price, loadedPrice {
            RText(Self.formatPrice(price), .heading26, weight: .heavy, color: chartColor)
          } else {
            EthSkeleton(width: 130, height: 18)
          }
        }
        GeometryReader { geometry in
          if loadedChart {
            EthCardChart(points: chartPoints, width: geometry.size.width, color: chartColor)
          } else if noChartData {
            RText(loadedPrice ? "No Chart Data" : "No Price Data", .title20, weight: .semibold)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
          } else if !AppEnvironment.isTest {
            ProgressView().tint(chartColor).frame(width: 30, height: 30)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
          }
        }
        .frame(height: 80)
        if !loadedPrice {
          EthSkeleton(width: nil, height: 36)
        } else if addCashEnabled {
          TintButton(title: "\u{10036F} \(isCashEnabled ? L.t("cash.add_cash") : L.t("button.buy_eth"))", accent: chartColor, height: 36, style: .translucent, onPress: onPressBuy)
        }
      }
      .contentShape(Rectangle())
      .onTapGesture { if price != nil { onPressAsset() } }
    }
    .task(id: loadedChart) {
      noChartData = false
      guard !loadedChart else { return }
      try? await Task.sleep(for: .seconds(20))
      if !Task.isCancelled { noChartData = true }
    }
    .accessibilityIdentifier("eth-card")
  }

  /// EthCard.tsx:37-43,204: `ethAsset.native.price.display`, formatted in the selected native currency.
  static func formatPrice(_ value: Double) -> String {
    AmountFormatting.nativeDisplay(Decimal(value))
  }

  static func formatChange(_ value: Double) -> String {
    let digits = value > 0 && value < 1 ? min(8, max(2, Int(floor(-log10(value))) + 2)) : 2
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .decimal
    formatter.minimumFractionDigits = 2
    formatter.maximumFractionDigits = digits
    formatter.roundingMode = .halfUp
    return formatter.string(from: NSNumber(value: value)) ?? ""
  }
}

private struct EthChainBadge: View {
  let url: URL?
  @Environment(\.colorScheme) private var colorScheme
  var body: some View {
    if let url {
      let image = AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
        .frame(width: 32, height: 32)
        .offset(x: -6, y: -4)
        .frame(width: 20, height: 20, alignment: .topLeading)
      if colorScheme == .dark {
        image.clipShape(Circle())
      } else {
        image
      }
    }
  }
}

private struct EthSkeleton: View {
  let width: CGFloat?
  let height: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var moving = false
  var body: some View {
    GeometryReader { geometry in
      Capsule().fill(RColor.Legacy.skeleton)
        .overlay {
          if !reduceMotion {
            LinearGradient(colors: [.clear, RColor.Legacy.shimmer, .clear], startPoint: .leading, endPoint: .trailing)
              .frame(width: geometry.size.width)
              .offset(x: moving ? geometry.size.width * 1.5 : -geometry.size.width * 1.5)
              .clipShape(Capsule())
          }
        }
        .clipped()
    }
    .frame(width: width, height: height)
    .onAppear {
      withAnimation(.timingCurve(0.76, 0, 0.24, 1, duration: 2.5).repeatForever(autoreverses: false)) { moving = true }
    }
  }
}

private struct EthCardChart: View {
  let points: [EthChartPoint]
  let width: CGFloat
  let color: Color
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var pulse = false

  var body: some View {
    let values = points
    if values.count > 1, let low = values.min(by: { $0.y < $1.y }),
       let high = values.max(by: { $0.y < $1.y }),
       let first = values.first, let last = values.last, last.x > first.x {
      let chartWidth = max(0, width - 32)
      let padding = max((high.y - low.y) * 0.005, low.y * 0.005)
      let lower = low.y - padding
      let range = high.y + padding - lower
      let positions = values.map { point in
        CGPoint(x: chartWidth * CGFloat((point.x - first.x) / (last.x - first.x)),
                y: range == 0 ? 40 : 80 * CGFloat((high.y + padding - point.y) / range))
      }
      ZStack(alignment: .topLeading) {
        EthBasisLine(points: positions)
          .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        if let last = positions.last {
          if !AppEnvironment.isTest {
            Circle().fill(color.opacity(pulse ? 0 : 0.5)).frame(width: 10, height: 10)
              .scaleEffect(pulse ? 4 : 1).position(last)
          }
          Circle().fill(color).frame(width: 10, height: 10)
            .shadow(color: (colorScheme == .dark ? Color.black : color).opacity(0.6), radius: 4.5, x: 0, y: 3).position(last)
        }
        label(high.y, x: chartWidth * CGFloat((high.x - first.x) / (last.x - first.x)), top: -25)
        label(low.y, x: chartWidth * CGFloat((low.x - first.x) / (last.x - first.x)), top: 80 + 25 - FontMetrics.capHeight(13))
      }
      .frame(width: width, height: 80, alignment: .topLeading)
      .onAppear {
        guard !reduceMotion && !AppEnvironment.isTest else { return }
        withAnimation(.linear(duration: 1.25).delay(0.75).repeatForever(autoreverses: false)) { pulse = true }
      }
    }
  }

  // useChartThrottledPoints: resample in time, then retain the original extrema.
  static func interpolated(_ data: [EthChartPoint]) -> [EthChartPoint] {
    guard data.count > 1, let first = data.first, let last = data.last, last.x > first.x else { return data }
    let count = data.count
    var slopes = [Double](repeating: 0, count: count - 1)
    var tangents = [Double](repeating: 0, count: count)
    for i in 0..<(count - 1) {
      let dx = data[i + 1].x - data[i].x
      guard dx > 0 else { return data }
      slopes[i] = (data[i + 1].y - data[i].y) / dx
      if i > 0 { tangents[i] = (slopes[i - 1] + slopes[i]) / 2 }
    }
    tangents[0] = slopes[0]
    tangents[count - 1] = slopes[count - 2]
    for i in slopes.indices where slopes[i] == 0 {
      tangents[i] = 0
      tangents[i + 1] = 0
    }
    for i in slopes.indices where slopes[i] != 0 {
      let alpha = tangents[i] / slopes[i]
      let beta = tangents[i + 1] / slopes[i]
      let distance = alpha * alpha + beta * beta
      if distance > 9 {
        let tau = 3 / sqrt(distance)
        tangents[i] = tau * alpha * slopes[i]
        tangents[i + 1] = tau * beta * slopes[i]
      }
    }
    var sampled: [EthChartPoint] = []
    sampled.reserveCapacity(102)
    var i = 0
    for j in 0..<100 {
      let x = first.x + (last.x - first.x) * Double(j) / 99
      while i + 1 < count - 1 && data[i + 1].x <= x { i += 1 }
      let h = data[i + 1].x - data[i].x
      let t = (x - data[i].x) / h
      let t2 = t * t, t3 = t2 * t
      let y = (2 * t3 - 3 * t2 + 1) * data[i].y
        + (t3 - 2 * t2 + t) * h * tangents[i]
        + (-2 * t3 + 3 * t2) * data[i + 1].y
        + (t3 - t2) * h * tangents[i + 1]
      sampled.append(EthChartPoint(x: x, y: y))
    }
    guard let high = data.max(by: { $0.y < $1.y }), let low = data.min(by: { $0.y < $1.y }) else { return sampled }
    for extreme in [high, low].sorted(by: { $0.x < $1.x }) {
      guard let index = sampled.firstIndex(where: { $0.x >= extreme.x }) else {
        sampled.append(extreme)
        continue
      }
      if sampled[index].x == extreme.x { continue }
      if index > 0 { sampled.remove(at: index - 1) }
      let insertion = index > 0 ? index - 1 : index
      sampled[insertion] = extreme
    }
    return sampled
  }

  private func label(_ value: Double, x: CGFloat, top: CGFloat) -> some View {
    RText(EthCard.formatPrice(value), .caption13, weight: .bold, color: color.opacity(0.8))
      .fixedSize()
      .alignmentGuide(.leading) { dimensions in
        let centered = min(max(x - dimensions.width / 2, 12), width + 80 - dimensions.width - 12)
        return -centered
      }
      .offset(y: top)
  }
}

private struct EthBasisLine: Shape {
  let points: [CGPoint]
  func path(in rect: CGRect) -> Path {
    var path = Path()
    guard let first = points.first, points.count > 1 else { return path }
    path.move(to: first)
    if points.count == 2 { path.addLine(to: points[1]); return path }
    func weighted(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> CGPoint {
      CGPoint(x: (a.x + 4 * b.x + c.x) / 6, y: (a.y + 4 * b.y + c.y) / 6)
    }
    path.addLine(to: CGPoint(x: (5 * first.x + points[1].x) / 6, y: (5 * first.y + points[1].y) / 6))
    for i in 1..<(points.count - 1) {
      let a = points[i - 1], b = points[i], c = points[i + 1]
      path.addCurve(to: weighted(a, b, c),
                    control1: CGPoint(x: (2 * a.x + b.x) / 3, y: (2 * a.y + b.y) / 3),
                    control2: CGPoint(x: (a.x + 2 * b.x) / 3, y: (a.y + 2 * b.y) / 3))
    }
    let last = points[points.count - 1], before = points[points.count - 2]
    path.addCurve(to: CGPoint(x: (before.x + 5 * last.x) / 6, y: (before.y + 5 * last.y) / 6),
                  control1: CGPoint(x: (2 * before.x + last.x) / 3, y: (2 * before.y + last.y) / 3),
                  control2: CGPoint(x: (before.x + 2 * last.x) / 3, y: (before.y + 2 * last.y) / 3))
    path.addLine(to: last)
    return path
  }
}

@MainActor @Observable
final class EthCardLoader {
  private static let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { price { value relativeChange24h } priceCharts { day { points } } } }"
  private(set) var price: Double?
  private(set) var priceChange24h: Double?
  private(set) var chartPoints: [EthChartPoint] = []
  private(set) var error: Error?
  init() {
    restore(currency: NativeCurrency.selected.code)
  }

  private func restore(currency: String) {
    guard let token = ExternalTokenCache.cached(address: "eth", chainID: 1, currency: currency, query: Self.query) else {
      price = nil
      priceChange24h = nil
      chartPoints = []
      return
    }
    apply(token)
  }

  private func apply(_ value: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: ["data": ["token": value]]),
          let token = try? JSONDecoder().decode(TokenResponse.self, from: data).data?.token else { return }
    price = token.price?.value
    priceChange24h = token.price?.relativeChange24h
    let points = token.priceCharts?.day?.points?.compactMap { point -> EthChartPoint? in
      guard point.count >= 2, point[0].isFinite, point[1].isFinite, point[1] != 0 else { return nil }
      return EthChartPoint(x: point[0], y: point[1])
    } ?? []
    chartPoints = EthCardChart.interpolated(points)
  }

  func load() async {
    error = nil
    do {
      let currency = NativeCurrency.selected.code
      restore(currency: currency)
      let token = try await ExternalTokenCache.fetch(address: "eth", chainID: 1, currency: currency, query: Self.query)
      guard NativeCurrency.selected.code == currency else { return }
      apply(token)
    } catch {
      self.error = error
    }
  }

  private struct TokenResponse: Decodable {
    struct Payload: Decodable {
      struct Token: Decodable {
        struct Price: Decodable { let value: Double?; let relativeChange24h: Double? }
        struct Charts: Decodable {
          struct Series: Decodable { let points: [[Double]]? }
          let day: Series?
        }
        let price: Price?
        let priceCharts: Charts?
      }
      let token: Token?
    }
    let data: Payload?
  }

}
