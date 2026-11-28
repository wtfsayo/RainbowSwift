import SwiftUI
import UIKit

private struct ChartExtremeLabel: View {
  let text: String
  let color: Color
  let x: CGFloat
  let y: CGFloat
  let width: CGFloat
  @State private var labelWidth: CGFloat = 0

  var body: some View {
    RText(text, .deprecated14, weight: .bold, color: color)
      .fixedSize()
      .background(GeometryReader { geometry in
        Color.clear
          .onAppear { labelWidth = geometry.size.width }
          .onChange(of: geometry.size.width) { _, value in labelWidth = value }
      })
      .opacity(labelWidth == 0 ? 0 : 1)
      .position(x: min(max(x, 12 + labelWidth / 2), width - 12 - labelWidth / 2), y: y)
  }
}

struct AssetChart: View {
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorMode) private var colorMode
  @Environment(\.scenePhase) private var scenePhase
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @AppStorage("nativeCurrency") private var currencyCode = "USD"
  @State private var liveTokens = LiveTokenStore()
  let asset: WalletAsset
  let accent: Color
  var candleChart: (Binding<Double?>, Binding<Double?>, Binding<Bool>, Binding<String>) -> AnyView
  var background: Color { colorScheme == .dark ? accent.interpolated(to: .black, t: 0.8) : .white }
  @State private var period: AssetChartPeriod = .day
  @State private var points: [AssetChartPoint] = []
  @State private var chartFailed = false
  @State private var chartLoading = true
  @State private var selectedPoint: AssetChartPoint?
  @AppStorage("chartSettings.showCandles") private var storedShowCandles = true
  @AppStorage("experimental.Candlestick Charts") private var experimentalCandles = ExperimentalFlags.Flag.candlestickCharts.defaultValue
  private var showCandles: Bool {
    (experimentalCandles || remoteConfig.bool("candlestick_charts_enabled")) && storedShowCandles
  }
  @State private var candlePrice: Double?
  @State private var candleChange: Double?
  @State private var candleInspecting = false
  @State private var candleTimeframe = "1H"

  private var fallbackPrice: Double? {
    asset.nativePrice.map { NSDecimalNumber(decimal: $0).doubleValue } ?? asset.priceUSD
  }

  var body: some View {
    chart
    .task(id: "\(asset.id)-\(period.rawValue)-\(currencyCode)") {
      selectedPoint = nil
      chartLoading = points.isEmpty
      while !Task.isCancelled {
        do {
          let result = try await AssetChartAPI.chart(asset: asset, period: period)
          guard !Task.isCancelled else { return }
          if !result.isEmpty { points = result }
          chartFailed = false
        } catch {
          guard !Task.isCancelled else { return }
          chartFailed = points.isEmpty
        }
        chartLoading = false
        try? await Task.sleep(for: .seconds(30))
      }
    }
    .task(id: "\(asset.id)-\(scenePhase)-\(currencyCode)") {
      guard scenePhase == .active else { return }
      while !Task.isCancelled {
        try? await liveTokens.refresh(address: asset.address, chainId: asset.chainId, currency: currencyCode)
        do { try await Task.sleep(for: LiveTokenStore.refreshInterval) } catch { return }
      }
    }
  }

  private var chart: some View {
    VStack(alignment: .leading, spacing: 28) {
      VStack(alignment: .leading, spacing: 20) {
        if let price = showCandles ? (candlePrice ?? liveTokens.quote?.value ?? fallbackPrice) : (selectedPoint?.price ?? liveTokens.quote?.value ?? fallbackPrice), price != 0 {
          AnimatedNumber(value: priceDisplay(price), type: .heading34, disabled: !showCandles && selectedPoint != nil,
                         easingMaskColor: background)
        } else {
          RText(L.t("expanded_state.chart.no_price_data"), .heading34, weight: .heavy)
        }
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
              .background(colorScheme == .dark ? Color.white.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 10))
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
      .animation(.easeInOut(duration: 0.16), value: candleInspecting)
      if showCandles {
        candleChart($candlePrice, $candleChange, $candleInspecting, $candleTimeframe)
          .padding(.horizontal, -24)
          .padding(.top, 5)
          .overlay(alignment: .bottomTrailing) { chartTypeToggle.padding(.trailing, 6).offset(y: -2) }
      } else {
      VStack(spacing: 20) {
        AssetLineChart(points: points, color: accent, background: background,
                       valueFormatter: priceDisplay, selectedPoint: $selectedPoint,
                       loading: chartLoading)
        .frame(height: 234)
        .padding(.top, 20)
        .padding(.bottom, 32)
        .padding(.horizontal, -24)
        HStack(spacing: 12) {
          GeometryReader { geometry in
            let width = (geometry.size.width - 12) / 5
            ZStack(alignment: .leading) {
              Capsule().fill(accent.opacity(0.06))
                .overlay(Capsule().stroke(accent.opacity(0.06), lineWidth: 1))
                .frame(width: width, height: 34)
                .offset(x: CGFloat(AssetChartPeriod.allCases.firstIndex(of: period) ?? 0) * (width + 3))
                .animation(.interpolatingSpring(mass: 0.8, stiffness: 500, damping: 70), value: period)
              HStack(spacing: 3) {
                ForEach(AssetChartPeriod.allCases) { item in
                  Button {
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    period = item
                  } label: {
                    RText(item.label, .sub15, weight: item == period ? .heavy : .bold,
                          resolvedColor: { [self] mode, contextAccent in item == period ? accent : RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) })
                      .frame(width: width, height: 34)
                  }
                  .buttonStyle(.plain)
                }
              }
            }
          }
          .frame(height: 34)
          chartTypeToggle
        }
      }
      }
    }
  }

  private var chartTypeToggle: some View {
    Button {
      UIImpactFeedbackGenerator(style: .soft).impactOccurred()
      storedShowCandles.toggle()
    } label: {
      HStack(spacing: 2) {
        candleIcon(color: RColor.negative, height: 8)
        candleIcon(color: RColor.positive, height: 10)
      }
      .frame(width: 34, height: 34)
      .background(accent.opacity(showCandles ? 0.08 : 0.04), in: Circle())
      .overlay(Circle().stroke(accent.opacity(colorScheme == .dark ? 0.08 : 0.04), lineWidth: 2))
    }
    .buttonStyle(.plain)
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
    let symbol = NativeCurrency.selected.symbol
    let magnitude = abs(price)
    let sign = price < 0 ? "-" : ""
    if magnitude >= 1_000_000 {
      let exponent = Int(floor(log10(magnitude)))
      let superscripts = Array("⁰¹²³⁴⁵⁶⁷⁸⁹")
      let digits = String(exponent).compactMap(\.wholeNumberValue).map { String(superscripts[$0]) }.joined()
      return "\(symbol)\(sign)\(String(format: "%.2f", magnitude / pow(10, Double(exponent))))×10\(digits)"
    }
    if magnitude >= 10 { return symbol + sign + AmountFormatting.grouped(AmountFormatting.round(Decimal(magnitude), places: 2), fractionDigits: 2) }
    if magnitude >= 1 {
      return "\(symbol)\(sign)" + AmountFormatting.grouped(AmountFormatting.round(Decimal(magnitude), places: 4), fractionDigits: 4)
    }
    if magnitude == 0 { return "\(symbol)0.00" }
    if magnitude >= 0.0001 {
      let places = max(4, Int(ceil(-log10(magnitude))) + 3)
      return "\(symbol)\(sign)" + String(format: "%.*f", places, magnitude)
    }
    let parts = String(magnitude).lowercased().split(separator: "e")
    let mantissa = String(parts[0])
    let significant: Substring
    let zeros: Int
    if parts.count == 2, let exponent = Int(parts[1]) {
      zeros = -exponent - 1
      significant = mantissa.replacingOccurrences(of: ".", with: "").prefix(4)
    } else {
      let fraction = mantissa.dropFirst(2)
      zeros = fraction.prefix { $0 == "0" }.count
      significant = fraction.dropFirst(zeros).prefix(4)
    }
    let subscriptDigits = Array("₀₁₂₃₄₅₆₇₈₉")
    let zeroCount = String(zeros).compactMap(\.wholeNumberValue).map { String(subscriptDigits[$0]) }.joined()
    return "\(symbol)\(sign)0.0\(zeroCount)\(significant)"
  }

  private var change: Double? {
    if showCandles { return candleChange ?? liveTokens.quote?.dayChange ?? asset.relativeChange24h }
    if selectedPoint == nil && period == .day { return liveTokens.quote?.dayChange ?? asset.relativeChange24h }
    if selectedPoint == nil && period == .hour { return liveTokens.quote?.hourChange ?? asset.relativeChange24h }
    guard let first = points.first?.price, first != 0, let last = selectedPoint?.price ?? points.last?.price else { return nil }
    return (last - first) / first * 100
  }
}

struct ChartPoint: Equatable {
  let timestamp: Double
  let value: Double

  init(timestamp: Double, value: Double) {
    self.timestamp = timestamp
    self.value = value
  }

  init(timestamp: Double, price: Double) {
    self.init(timestamp: timestamp, value: price)
  }

  var price: Double { value }
}

struct AssetLineChart: View {
  let points: [ChartPoint]
  let color: Color
  let background: Color
  let valueFormatter: (Double) -> String
  @Binding var selectedPoint: ChartPoint?
  var loading = false
  var showExtremes = true
  var showEndpoint = true
  var valueDomain: ClosedRange<Double>? = nil
  var timeDomain: ClosedRange<Double>? = nil
  var excludeZero = true
  var lineWidth: CGFloat = 3.5
  @State private var scrubPosition: CGFloat?
  @State private var showLoadingSpinner = false
  @State private var spinnerRotating = false

  init(points: [ChartPoint], color: Color, background: Color,
       valueFormatter: @escaping (Double) -> String, selectedPoint: Binding<ChartPoint?>,
       loading: Bool = false, showExtremes: Bool = true, showEndpoint: Bool = true,
       valueDomain: ClosedRange<Double>? = nil, timeDomain: ClosedRange<Double>? = nil,
       excludeZero: Bool = true, lineWidth: CGFloat = 3.5) {
    self.points = points
    self.color = color
    self.background = background
    self.valueFormatter = valueFormatter
    self._selectedPoint = selectedPoint
    self.loading = loading
    self.showExtremes = showExtremes
    self.showEndpoint = showEndpoint
    self.valueDomain = valueDomain
    self.timeDomain = timeDomain
    self.excludeZero = excludeZero
    self.lineWidth = lineWidth
  }
  @State private var pulseStart = Date()

  var body: some View {
    GeometryReader { geometry in
      if points.count > 1 {
        let line = AssetChartLine(points: points, valueDomain: valueDomain, timeDomain: timeDomain, excludeZero: excludeZero)
        let chartRect = CGRect(x: 0, y: showEndpoint ? 6 : 0,
                               width: max(geometry.size.width - (showEndpoint ? 32 : 0), 1),
                               height: max(geometry.size.height - (showEndpoint ? 12 : 0), 1))
        let positions = line.positions(in: chartRect)
        ZStack(alignment: .topLeading) {
          MorphingChartPath(positions: positions)
            .stroke(selectedPoint == nil ? color : color.interpolated(to: background, t: 0.3),
                    style: StrokeStyle(lineWidth: selectedPoint == nil ? lineWidth : min(lineWidth, 3), lineCap: .round, lineJoin: .round))
            .animation(.easeInOut(duration: 0.08), value: selectedPoint == nil)
            .animation(.easeInOut(duration: 0.3), value: points)
          if showEndpoint, let end = positions.last {
            if !AppEnvironment.isTest && selectedPoint == nil {
              TimelineView(.animation) { context in
                let phase = context.date.timeIntervalSince(pulseStart).truncatingRemainder(dividingBy: 2)
                let progress = min(max(phase / 1.25, 0), 1)
                let eased = progress < 0.5 ? 2 * progress * progress : 1 - pow(-2 * progress + 2, 2) / 2
                Circle().fill(color.opacity(0.5 * (1 - eased)))
                  .frame(width: 10, height: 10).scaleEffect(CGFloat(1 + 3 * eased)).position(end)
              }
            }
            Circle().fill(selectedPoint == nil ? color : color.interpolated(to: background, t: 0.3))
              .frame(width: 10, height: 10)
              .animation(.easeInOut(duration: 0.08), value: selectedPoint == nil)
              .shadow(color: .black.opacity(0.6), radius: 4.5, y: 3).position(end)
              .animation(.easeInOut(duration: 0.3), value: points)
          }
          if showExtremes,
             let low = points.filter({ !excludeZero || $0.value != 0 }).min(by: { $0.value < $1.value }),
             let high = points.filter({ !excludeZero || $0.value != 0 }).max(by: { $0.value < $1.value }),
             let first = points.first, let last = points.last, last.timestamp > first.timestamp {
            ChartExtremeLabel(text: valueFormatter(high.value), color: color.opacity(0.8),
                              x: chartRect.width * CGFloat((high.timestamp - first.timestamp) / (last.timestamp - first.timestamp)),
                              y: -19, width: geometry.size.width)
            ChartExtremeLabel(text: valueFormatter(low.value), color: color.opacity(0.8),
                              x: chartRect.width * CGFloat((low.timestamp - first.timestamp) / (last.timestamp - first.timestamp)),
                              y: geometry.size.height + 19, width: geometry.size.width)
          }
          if let x = scrubPosition, let y = line.y(at: x, positions: positions) {
            Circle().fill(color.opacity(0.06)).frame(width: 40, height: 40).position(x: x, y: y)
              .transition(.scale.combined(with: .opacity))
            Circle().fill(color).frame(width: 10, height: 10).position(x: x, y: y)
              .transition(.scale.combined(with: .opacity))
          }
        }
        .animation(.interpolatingSpring(mass: 1, stiffness: 600, damping: 15), value: scrubPosition == nil)
        .overlay {
          ChartScrubGesture { location in
            guard let location else {
              if scrubPosition != nil { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
              selectedPoint = nil
              scrubPosition = nil
              pulseStart = Date()
              return
            }
            let width = chartRect.width
            let raw = location.x
            let x = raw < 30 ? max(3 * raw - 60, 0) : width - raw < 30 ? min(30 + 2 * raw - width, width) : raw
            if scrubPosition == nil { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
            scrubPosition = min(max(x, 0), width)
            guard let first = points.first, let last = points.last, last.timestamp >= first.timestamp else { return }
            let domain = timeDomain ?? (first.timestamp...last.timestamp)
            let time = domain.lowerBound + (domain.upperBound - domain.lowerBound) * Double(scrubPosition! / width)
            selectedPoint = points.min { abs($0.timestamp - time) < abs($1.timestamp - time) }
          }
        }
      } else if loading {
        Color.clear
      } else {
        RText("􀋪  " + L.t("expanded_state.chart.no_chart_data"), .body17, weight: .heavy, token: .labelQuaternary)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .overlay {
      if loading && showLoadingSpinner {
        Image("DiscoverSearchSpinner")
          .resizable()
          .renderingMode(.template)
          .foregroundStyle(color)
          .frame(width: 30, height: 30)
          .rotationEffect(.degrees(spinnerRotating ? 360 : 0))
          .onAppear {
            withAnimation(.linear(duration: 0.5).repeatForever(autoreverses: false)) { spinnerRotating = true }
          }
          .allowsHitTesting(false)
      }
    }
    .task(id: loading) {
      showLoadingSpinner = false
      spinnerRotating = false
      guard loading else { return }
      do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
      showLoadingSpinner = true
    }
  }
}

private struct ChartCoordinates: VectorArithmetic {
  var values: [Double]
  static var zero: Self { Self(values: []) }
  static func + (lhs: Self, rhs: Self) -> Self {
    Self(values: (0..<max(lhs.values.count, rhs.values.count)).map {
      (lhs.values.indices.contains($0) ? lhs.values[$0] : 0) +
      (rhs.values.indices.contains($0) ? rhs.values[$0] : 0)
    })
  }
  static func - (lhs: Self, rhs: Self) -> Self {
    Self(values: (0..<max(lhs.values.count, rhs.values.count)).map {
      (lhs.values.indices.contains($0) ? lhs.values[$0] : 0) -
      (rhs.values.indices.contains($0) ? rhs.values[$0] : 0)
    })
  }
  mutating func scale(by rhs: Double) { values = values.map { $0 * rhs } }
  var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }
}

private struct MorphingChartPath: Shape {
  var animatableData: ChartCoordinates

  init(positions: [CGPoint]) {
    guard positions.count > 1 else {
      animatableData = .zero
      return
    }
    var coordinates: [Double] = []
    coordinates.reserveCapacity(200)
    for index in 0..<100 {
      let position = Double(index) * Double(positions.count - 1) / 99
      let lower = Int(position)
      let upper = min(lower + 1, positions.count - 1)
      let fraction = CGFloat(position - Double(lower))
      let point = CGPoint(x: positions[lower].x + (positions[upper].x - positions[lower].x) * fraction,
                          y: positions[lower].y + (positions[upper].y - positions[lower].y) * fraction)
      coordinates.append(Double(point.x))
      coordinates.append(Double(point.y))
    }
    animatableData = ChartCoordinates(values: coordinates)
  }

  func path(in rect: CGRect) -> Path {
    let values = animatableData.values
    let points = stride(from: 0, to: values.count - values.count % 2, by: 2).map {
      CGPoint(x: values[$0], y: values[$0 + 1])
    }
    return AssetChartLine(points: []).path(positions: points)
  }
}

struct ChartSeries {
  let points: [ChartPoint]
  let color: Color
  var label: String? = nil
}

struct MultiSeriesLineChart: View {
  @Environment(\.colorMode) private var colorMode
  @Environment(\.colorScheme) private var colorScheme
  let series: [ChartSeries]
  @State private var selectedX: CGFloat?
  @State private var selectedTime: Double?

  var body: some View {
    let all = series.flatMap(\.points)
    if let first = all.map(\.timestamp).min(), let last = all.map(\.timestamp).max(),
       let minimum = all.map(\.value).min(), let maximum = all.map(\.value).max(), first < last {
      let padding = max((maximum - minimum) * 0.1, 0.02)
      let lower = max(0, minimum - padding)
      let upper = min(1, maximum + padding)
      let domain = lower < upper ? lower...upper : 0.0...1.0
      VStack(alignment: .leading, spacing: 6) {
        if series.contains(where: { $0.label != nil }) {
          HStack(spacing: 16) {
            ForEach(Array(series.enumerated()), id: \.offset) { _, item in
              if let label = item.label {
                HStack(spacing: 6) {
                  Circle().fill(item.color).frame(width: 6, height: 6)
                  RText(label, .caption13, weight: .bold, token: .labelSecondary, numberOfLines: 1)
                  if let selectedTime,
                     let point = item.points.min(by: { abs($0.timestamp - selectedTime) < abs($1.timestamp - selectedTime) }) {
                    RText("\(Int((point.value * 100).rounded()))%", .caption13, weight: .heavy, color: item.color)
                  }
                }
              }
            }
          }
          .frame(height: 18)
        }
        GeometryReader { geometry in
          let rect = CGRect(x: 0, y: 0, width: max(1, geometry.size.width - 48),
                            height: max(1, geometry.size.height - 33))
          ZStack(alignment: .topLeading) {
            Canvas { context, _ in
              for i in 0...4 {
                let y = rect.height * CGFloat(i) / 4
                var grid = Path()
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: rect.width, y: y))
                context.stroke(grid, with: .color(RForeground.separatorSecondary.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light))), lineWidth: 1)
                let value = domain.upperBound - (domain.upperBound - domain.lowerBound) * Double(i) / 4
                context.draw(Text("\(Int((value * 100).rounded()))%")
                  .font(.system(size: 10, weight: .medium)).foregroundColor(RForeground.labelTertiary.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light))),
                  at: CGPoint(x: rect.width + 12, y: y), anchor: .leading)
              }
              let format = Date.FormatStyle().month(.abbreviated).day().hour().minute()
              context.draw(Text(Date(timeIntervalSince1970: first).formatted(format))
                .font(.system(size: 10)).foregroundColor(RForeground.labelTertiary.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light))),
                at: CGPoint(x: 16, y: rect.height + 10), anchor: .topLeading)
              context.draw(Text(Date(timeIntervalSince1970: last).formatted(format))
                .font(.system(size: 10)).foregroundColor(RForeground.labelTertiary.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light))),
                at: CGPoint(x: geometry.size.width - 16, y: rect.height + 10), anchor: .topTrailing)
              for item in series where item.points.count > 1 {
                let line = AssetChartLine(points: item.points, valueDomain: domain,
                                          timeDomain: first...last, excludeZero: false)
                let positions = line.positions(in: rect)
                context.stroke(line.path(positions: positions), with: .color(item.color),
                               style: StrokeStyle(lineWidth: 3.25, lineCap: .round, lineJoin: .round))
                if let end = positions.last {
                  context.fill(Path(ellipseIn: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8)),
                               with: .color(item.color))
                }
                if let x = selectedX, let y = line.y(at: x, positions: positions) {
                  context.fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 3, width: 6, height: 6)),
                               with: .color(item.color))
                }
              }
              if let x = selectedX {
                var crosshair = Path()
                crosshair.move(to: CGPoint(x: x, y: 0)); crosshair.addLine(to: CGPoint(x: x, y: rect.height))
                context.stroke(crosshair, with: .color(.white.opacity(0.25)), lineWidth: 2)
              }
            }
            ChartScrubGesture(duration: 0.16) { location in
              selectedX = location.map { min(max($0.x, 0), rect.width) }
              selectedTime = selectedX.map { first + (last - first) * Double($0 / rect.width) }
            }
          }
        }
      }
    }
  }
}

private struct ChartScrubGesture: UIViewRepresentable {
  var duration: TimeInterval = 0.06
  let update: (CGPoint?) -> Void
  func makeCoordinator() -> Coordinator { Coordinator(update: update) }
  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    let recognizer = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handle(_:)))
    recognizer.minimumPressDuration = duration
    recognizer.allowableMovement = .greatestFiniteMagnitude
    recognizer.cancelsTouchesInView = true
    view.addGestureRecognizer(recognizer)
    return view
  }
  func updateUIView(_ view: UIView, context: Context) { context.coordinator.update = update }
  final class Coordinator: NSObject {
    var update: (CGPoint?) -> Void
    init(update: @escaping (CGPoint?) -> Void) { self.update = update }
    @objc func handle(_ recognizer: UILongPressGestureRecognizer) {
      switch recognizer.state {
      case .began, .changed: update(recognizer.location(in: recognizer.view))
      case .ended, .cancelled, .failed: update(nil)
      default: break
      }
    }
  }
}

private struct AssetChartLine {
  let points: [AssetChartPoint]
  var valueDomain: ClosedRange<Double>? = nil
  var timeDomain: ClosedRange<Double>? = nil
  var excludeZero = true

  private var interpolated: [AssetChartPoint] {
    let data = points.filter { !excludeZero || $0.price != 0 }
    guard data.count > 1, let first = data.first, let last = data.last,
          last.timestamp > first.timestamp else { return data }
    let n = data.count
    var slopes = [Double](repeating: 0, count: n - 1)
    var tangents = [Double](repeating: 0, count: n)
    for i in 0..<(n - 1) {
      let dx = data[i + 1].timestamp - data[i].timestamp
      guard dx > 0 else { return data }
      slopes[i] = (data[i + 1].price - data[i].price) / dx
      if i > 0 { tangents[i] = (slopes[i - 1] + slopes[i]) / 2 }
    }
    tangents[0] = slopes[0]
    tangents[n - 1] = slopes[n - 2]
    for i in 0..<(n - 1) where slopes[i] == 0 {
      tangents[i] = 0
      tangents[i + 1] = 0
    }
    let adjustments: [(Int, Double, Double, Double)] = (0..<(n - 1)).compactMap { i in
      guard slopes[i] != 0 else { return nil }
      let a = tangents[i] / slopes[i], b = tangents[i + 1] / slopes[i]
      let distance = a * a + b * b
      return distance > 9 ? (i, a, b, 3 / sqrt(distance)) : nil
    }
    for (i, a, b, tau) in adjustments {
      tangents[i] = tau * a * slopes[i]
      tangents[i + 1] = tau * b * slopes[i]
    }
    var result: [AssetChartPoint] = []
    var index = 0
    for j in 0..<100 {
      let x = first.timestamp + (last.timestamp - first.timestamp) * Double(j) / 99
      while index < n - 2 && data[index + 1].timestamp <= x { index += 1 }
      let h = data[index + 1].timestamp - data[index].timestamp
      let t = (x - data[index].timestamp) / h
      let t2 = t * t, t3 = t2 * t
      let y = (2 * t3 - 3 * t2 + 1) * data[index].price
        + (t3 - 2 * t2 + t) * h * tangents[index]
        + (-2 * t3 + 3 * t2) * data[index + 1].price
        + (t3 - t2) * h * tangents[index + 1]
      result.append(AssetChartPoint(timestamp: x, price: y))
    }
    let extremes = [data.max { $0.price < $1.price }!, data.min { $0.price < $1.price }!]
      .sorted { $0.timestamp > $1.timestamp }
    var output: [AssetChartPoint] = []
    var added = [false, false]
    for (i, point) in result.enumerated() {
      var justAdded = [false, false]
      for j in 0..<2 {
        let extreme = extremes[j]
        if !added[j] && (output.last?.timestamp ?? -.infinity) <= extreme.timestamp && extreme.timestamp <= point.timestamp {
          added[j] = true
          justAdded[j] = true
          if extreme.timestamp != point.timestamp {
            if j == 0 || !justAdded[0] { if !output.isEmpty { output.removeLast() } }
            output.append(extreme)
          }
        }
      }
      if (!justAdded[0] && !justAdded[1]) || i == result.count - 1 { output.append(point) }
    }
    for j in 0..<2 where !added[j] { output.append(extremes[j]) }
    return output.sorted { $0.timestamp < $1.timestamp }
  }

  func positions(in rect: CGRect) -> [CGPoint] {
    let data = interpolated
    guard let low = data.map(\.price).min(), let high = data.map(\.price).max(),
          let first = data.first, let last = data.last, last.timestamp > first.timestamp else { return [] }
    let stable = Double(data.filter { abs($0.price - 1) < 0.01 }.count) / Double(data.count) > 0.95
    let padding = max((high - low) * 0.005, low * 0.005)
    let lower = valueDomain?.lowerBound ?? (stable ? low.rounded() : low - padding)
    let upper = valueDomain?.upperBound ?? (stable ? high.rounded() : high + padding)
    let start = timeDomain?.lowerBound ?? first.timestamp
    let end = timeDomain?.upperBound ?? last.timestamp
    return data.map { point in
      let x = rect.minX + rect.width * CGFloat((point.timestamp - start) / (end - start))
      let y = upper == lower ? rect.midY : rect.maxY - rect.height * CGFloat((point.price - lower) / (upper - lower))
      return CGPoint(x: x, y: y)
    }
  }

  func y(at x: CGFloat, positions: [CGPoint]) -> CGFloat? {
    var current = CGPoint.zero
    var result: CGFloat?
    path(positions: positions).cgPath.applyWithBlock { element in
      guard result == nil else { return }
      let points = element.pointee.points
      switch element.pointee.type {
      case .moveToPoint:
        current = points[0]
      case .addLineToPoint:
        let end = points[0]
        if x >= min(current.x, end.x) && x <= max(current.x, end.x) {
          let t = end.x == current.x ? 0 : (x - current.x) / (end.x - current.x)
          result = current.y + t * (end.y - current.y)
        }
        current = end
      case .addCurveToPoint:
        let start = current, c1 = points[0], c2 = points[1], end = points[2]
        if x >= start.x && x <= end.x {
          func coordinate(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat, _ t: CGFloat) -> CGFloat {
            let u = 1 - t
            return u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d
          }
          var low: CGFloat = 0, high: CGFloat = 1
          for _ in 0..<24 {
            let mid = (low + high) / 2
            if coordinate(start.x, c1.x, c2.x, end.x, mid) < x { low = mid } else { high = mid }
          }
          result = coordinate(start.y, c1.y, c2.y, end.y, (low + high) / 2)
        }
        current = end
      default:
        break
      }
    }
    return result
  }

  func path(positions p: [CGPoint]) -> Path {
    guard let first = p.first else { return Path() }
    var path = Path()
    path.move(to: first)
    guard p.count > 1 else { return path }
    path.addLine(to: CGPoint(x: (5 * p[0].x + p[1].x) / 6, y: (5 * p[0].y + p[1].y) / 6))
    if p.count > 2 {
      for i in 2..<p.count {
        let a = p[i - 2], b = p[i - 1], c = p[i]
        path.addCurve(to: CGPoint(x: (a.x + 4 * b.x + c.x) / 6, y: (a.y + 4 * b.y + c.y) / 6),
                      control1: CGPoint(x: (2 * a.x + b.x) / 3, y: (2 * a.y + b.y) / 3),
                      control2: CGPoint(x: (a.x + 2 * b.x) / 3, y: (a.y + 2 * b.y) / 3))
      }
    }
    let a = p[p.count - 2], b = p[p.count - 1]
    path.addCurve(to: CGPoint(x: (a.x + 5 * b.x) / 6, y: (a.y + 5 * b.y) / 6),
                  control1: CGPoint(x: (2 * a.x + b.x) / 3, y: (2 * a.y + b.y) / 3),
                  control2: CGPoint(x: (a.x + 2 * b.x) / 3, y: (a.y + 2 * b.y) / 3))
    path.addLine(to: b)
    return path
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

private typealias AssetChartPoint = ChartPoint

private enum AssetChartAPI {
  private struct Envelope<T: Decodable>: Decodable { let data: Payload<T>?; struct Payload<U: Decodable>: Decodable { let token: U? } }
  private struct ChartToken: Decodable { let priceCharts: [String: ChartSeries?]? }
  private struct ChartSeries: Decodable { let points: [[Double]]? }

  static func chart(asset: WalletAsset, period: AssetChartPeriod) async throws -> [AssetChartPoint] {
    let query = "query priceChart($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { priceCharts { \(period.rawValue) { points } } } }"
    let response: Envelope<ChartToken> = try await request(query: query, operation: "priceChart", address: asset.address, chainId: asset.chainId)
    var series = response.data?.token?.priceCharts?[period.rawValue] ?? nil
    if series?.points == nil, let mainnetAddress = asset.mainnetAddress {
      let fallback: Envelope<ChartToken> = try await request(query: query, operation: "priceChart", address: mainnetAddress, chainId: 1)
      series = fallback.data?.token?.priceCharts?[period.rawValue] ?? nil
    }
    return (series?.points ?? []).compactMap { pair in
      guard pair.count >= 2, pair[0].isFinite, pair[1].isFinite else { return nil }
      return AssetChartPoint(timestamp: pair[0], price: pair[1])
    }
  }
  private static func request<T: Decodable>(query: String, operation: String, address: String, chainId: Int) async throws -> T {
    guard let url = URL(string: Env.metadataGraphQLURL) else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": query, "operationName": operation,
      "variables": ["address": address, "chainId": chainId, "currency": NativeCurrency.selected.code]
    ])
    return try await decodeSuccessfulResponse(request)
  }
}
