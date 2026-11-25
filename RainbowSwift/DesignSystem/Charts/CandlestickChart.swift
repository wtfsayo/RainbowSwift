import SwiftUI

// Port of src/features/charts/candlestick and its platform candle endpoint.
struct CandlestickChart: View {
  let candles: [ChartCandle]
  var loading: Bool
  var failed: Bool
  var historyFailed: Bool
  var refreshFailed: Bool
  var onRetry: () -> Void
  var onLoadHistory: () -> Void
  private let symbol: String
  let accent: Color
  let background: Color
  @Binding var displayedPrice: Double?
  @Binding var displayedChange: Double?
  @Binding var isInspecting: Bool
  @Binding var timeframeLabel: String

  init(candles: [ChartCandle], symbol: String, accent: Color, background: Color,
       loading: Bool = false, failed: Bool = false, historyFailed: Bool = false,
       refreshFailed: Bool = false, onRetry: @escaping () -> Void = {},
       onLoadHistory: @escaping () -> Void = {},
       displayedPrice: Binding<Double?> = .constant(nil),
       displayedChange: Binding<Double?> = .constant(nil),
       isInspecting: Binding<Bool> = .constant(false),
       timeframeLabel: Binding<String> = .constant("1H")) {
    self.candles = candles
    self.loading = loading
    self.failed = failed
    self.historyFailed = historyFailed
    self.refreshFailed = refreshFailed
    self.onRetry = onRetry
    self.onLoadHistory = onLoadHistory
    self.symbol = symbol
    self.accent = accent
    self.background = background
    self._displayedPrice = displayedPrice
    self._displayedChange = displayedChange
    self._isInspecting = isInspecting
    self._timeframeLabel = timeframeLabel
  }

  @State private var width: CGFloat = 9
  @State private var zoomStart: CGFloat?
  @State private var offset: CGFloat = 0
  @State private var panStart: CGFloat?
  @State private var selected: Int?
  @State private var crosshairY: CGFloat = 0
  private let green = Color(red: 0, green: 0.8, blue: 75 / 255)
  private let red = Color(red: 250 / 255, green: 83 / 255, blue: 67 / 255)
  private var grid: Color { accent.opacity(0.12) }
  private var volume: Color { accent.opacity(0.24) }
  var body: some View {
    VStack(spacing: 0) {
      ZStack {
        if let selected, candles.indices.contains(selected) {
          candleCard(candles[selected])
        }
      }
      .frame(height: 75)
      .padding(.bottom, 20)
      GeometryReader { geometry in
        let size = geometry.size
        let plotHeight = max(1, size.height - 33)
        let plotWidth = max(1, size.width - 75)
        ZStack {
          if !candles.isEmpty {
            chart(size: CGSize(width: size.width, height: plotHeight), plotWidth: plotWidth)
              .frame(height: size.height, alignment: .top)
              .contentShape(Rectangle())
              .gesture(panGesture(plotWidth: plotWidth))
              .simultaneousGesture(zoomGesture(plotWidth: plotWidth))
              .simultaneousGesture(selectionGesture(plotWidth: plotWidth))
              .accessibilityElement(children: .ignore)
              .accessibilityLabel("\(symbol) candlestick chart")
              .accessibilityValue(accessibilityValue)
              .accessibilityAdjustableAction { direction in
                guard !candles.isEmpty else { return }
                let current = selected ?? candles.count - 1
                switch direction {
                case .increment: selected = min(candles.count - 1, current + 1)
                case .decrement: selected = max(0, current - 1)
                @unknown default: break
                }
              }
          } else if loading {
            ProgressView().tint(accent)
          } else if failed {
            Button("Unable to load chart · Retry", action: onRetry)
              .font(.system(size: 13, weight: .semibold)).foregroundStyle(accent)
          } else {
            Text("No chart data").font(.system(size: 13, weight: .semibold)).foregroundStyle(accent.opacity(0.6))
          }
        }
      }
      .frame(height: 260)
      if historyFailed || refreshFailed {
        Text(historyFailed ? "Unable to load earlier candles" : "Unable to refresh chart")
          .font(.system(size: 11)).foregroundStyle(accent.opacity(0.7))
      }
    }
    .background(background)
    .onChange(of: selected) { _, _ in publishPrice() }
    .onDisappear { isInspecting = false }
    .onChange(of: candles, initial: true) { old, new in
      if let selected, old.indices.contains(selected) {
        self.selected = new.firstIndex { $0.date == old[selected].date }
      }
      publishPrice()
    }
  }

  private var accessibilityValue: String {
    guard let candle = selected.flatMap({ candles.indices.contains($0) ? candles[$0] : nil }) ?? candles.last else { return "No data" }
    return "\(candle.date.formatted(date: .abbreviated, time: .shortened)), open \(price(candle.open)), high \(price(candle.high)), low \(price(candle.low)), close \(price(candle.close)), volume \(candle.volume.formatted())"
  }

  private func candleCard(_ candle: Candle) -> some View {
    HStack(alignment: .top) {
      VStack(alignment: .leading, spacing: 3) {
        Text(candle.date.formatted(date: .abbreviated, time: .shortened).uppercased())
        Text("OPEN  \(price(candle.open))")
        Text("CLOSE  \(price(candle.close))  \(candle.open == 0 ? 0 : (candle.close / candle.open - 1) * 100, specifier: "%+.2f")%")
          .foregroundStyle(candle.close >= candle.open ? green : red)
      }
      Spacer()
      VStack(alignment: .trailing, spacing: 3) {
        Text("\(price(candle.high))  HIGH")
        Text("\(price(candle.low))  LOW")
        Text("\(candle.volume.formatted(.number.notation(.compactName)))  VOL")
      }
    }
    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
    .foregroundStyle(accent)
    .padding(.horizontal, 16)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func chart(size: CGSize, plotWidth: CGFloat) -> some View {
    let stride = width * (1 + 3.4 / 12)
    let end = max(0, min(candles.count - 1, candles.count - 1 - Int(offset / stride)))
    let start = max(0, end - Int(ceil(plotWidth / stride)) - 1)
    let visible = candles[start...end]
    let low = visible.map(\.low).min() ?? 0
    let high = visible.map(\.high).max() ?? 1
    let range = high - low == 0 ? max(abs(high) * 0.01, 0.00000001) : high - low
    let minPrice = low - range * 0.1
    let maxPrice = high + range * 0.1
    let candleHeight = size.height * 0.825
    let maxVolume = visible.map(\.volume).max() ?? 0
    let origin = plotWidth - CGFloat(candles.count) * stride + offset
    func x(_ index: Int) -> CGFloat { origin + CGFloat(index) * stride + width / 2 }
    func y(_ price: Double) -> CGFloat { candleHeight * (1 - CGFloat((price - minPrice) / (maxPrice - minPrice))) }
    return Canvas { context, _ in
      var gridPath = Path()
      for i in 0...3 {
        let lineY = size.height * CGFloat(i) / 4
        gridPath.move(to: CGPoint(x: 0, y: lineY)); gridPath.addLine(to: CGPoint(x: size.width, y: lineY))
        let value = minPrice + Double(1 - lineY / candleHeight) * (maxPrice - minPrice)
        context.draw(Text(price(value)).font(.system(size: 10, weight: .medium).monospacedDigit()).foregroundColor(accent.opacity(0.5)), at: CGPoint(x: plotWidth + 8, y: lineY + (i == 0 ? 7 : 0)), anchor: .leading)
      }
      let gridStep = max(1, Int((plotWidth / stride / 6).rounded()))
      for index in start...end where index % gridStep == 0 {
        gridPath.move(to: CGPoint(x: x(index), y: 0)); gridPath.addLine(to: CGPoint(x: x(index), y: size.height))
      }
      context.stroke(gridPath, with: .color(grid), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
      for index in start...end {
        let candle = candles[index]
        let cx = x(index)
        let color = candle.close >= candle.open ? green : red
        if maxVolume > 0 {
          let height = CGFloat(pow(max(0, candle.volume / maxVolume), 0.7)) * size.height * 0.175
          let rect = CGRect(x: cx - width / 2, y: size.height - height, width: width, height: height)
          context.fill(Path(roundedRect: rect, cornerRadius: min(6, width / 3)), with: .color(volume))
        }
        var wick = Path(); wick.move(to: CGPoint(x: cx, y: y(candle.high))); wick.addLine(to: CGPoint(x: cx, y: y(candle.low)))
        context.stroke(wick, with: .color(color.opacity(0.7)), lineWidth: 1)
        let top = y(max(candle.open, candle.close))
        let rect = CGRect(x: cx - width / 2, y: top, width: width, height: max(0.7, y(min(candle.open, candle.close)) - top))
        context.fill(Path(roundedRect: rect, cornerRadius: min(6, width / 3)), with: .color(color))
      }
      if let last = candles.last, y(last.close) >= 0, y(last.close) <= size.height {
        var line = Path(); line.move(to: CGPoint(x: 0, y: y(last.close))); line.addLine(to: CGPoint(x: plotWidth, y: y(last.close)))
        context.stroke(line, with: .color((last.close >= last.open ? green : red).opacity(0.4)), lineWidth: 1)
      }
      if let selected, (start...end).contains(selected) {
        let cx = x(selected), cy = min(size.height, max(0, crosshairY - 68))
        var lines = Path(); lines.move(to: CGPoint(x: cx, y: 0)); lines.addLine(to: CGPoint(x: cx, y: size.height)); lines.move(to: CGPoint(x: 0, y: cy)); lines.addLine(to: CGPoint(x: plotWidth, y: cy))
        context.stroke(lines, with: .color(.white.opacity(0.6)), style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
        context.fill(Path(ellipseIn: CGRect(x: cx - 3, y: cy - 3, width: 6, height: 6)), with: .color(.white))
      }
      context.draw(Text(candles[start].date.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 10)).foregroundColor(accent.opacity(0.5)), at: CGPoint(x: 16, y: size.height + 10), anchor: .topLeading)
      context.draw(Text(candles[end].date.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 10)).foregroundColor(accent.opacity(0.5)), at: CGPoint(x: size.width - 16, y: size.height + 10), anchor: .topTrailing)
    }
  }

  private func panGesture(plotWidth: CGFloat) -> some Gesture {
    DragGesture(minimumDistance: 8).onChanged { value in
      guard selected == nil else { return }
      if panStart == nil { panStart = offset }
      offset = clampOffset((panStart ?? 0) + value.translation.width, plotWidth: plotWidth)
      if offset > max(0, CGFloat(candles.count) * width * (1 + 3.4 / 12) - plotWidth * 4) {
        onLoadHistory()
      }
    }.onEnded { _ in panStart = nil }
  }

  private func zoomGesture(plotWidth: CGFloat) -> some Gesture {
    MagnificationGesture().onChanged { scale in
      if zoomStart == nil { zoomStart = width }
      let oldWidth = width
      width = min(20, max(2, (zoomStart ?? 9) * scale))
      offset = clampOffset(offset * width / oldWidth, plotWidth: plotWidth)
    }.onEnded { _ in zoomStart = nil }
  }

  private func selectionGesture(plotWidth: CGFloat) -> some Gesture {
    LongPressGesture(minimumDuration: 0.16).sequenced(before: DragGesture(minimumDistance: 0))
      .onChanged { value in
        if case .second(true, let drag) = value, let drag {
          let stride = width * (1 + 3.4 / 12)
          let origin = plotWidth - CGFloat(candles.count) * stride + offset
          crosshairY = drag.location.y
          selected = min(candles.count - 1, max(0, Int((drag.location.x - origin) / stride)))
        }
      }.onEnded { _ in selected = nil }
  }

  private func clampOffset(_ value: CGFloat, plotWidth: CGFloat) -> CGFloat {
    min(max(0, CGFloat(candles.count) * width * (1 + 3.4 / 12) - plotWidth), max(0, value))
  }

  private func price(_ value: Double) -> String {
    let digits = abs(value) >= 1 ? 2 : min(10, max(2, Int(-floor(log10(max(abs(value), 0.000000001)))) + 3))
    return value.formatted(.currency(code: "USD").precision(.fractionLength(2...digits)))
  }


  private func publishPrice() {
    let active = selected.flatMap { candles.indices.contains($0) ? candles[$0] : nil }
    let candle = active ?? candles.last
    displayedPrice = candle?.close
    displayedChange = candle.flatMap { $0.open == 0 ? nil : ($0.close / $0.open - 1) * 100 }
    isInspecting = active != nil
  }

}


struct ChartCandle: Equatable {
  let date: Date
  let open: Double
  let high: Double
  let low: Double
  let close: Double
  let volume: Double
}

private typealias Candle = ChartCandle

