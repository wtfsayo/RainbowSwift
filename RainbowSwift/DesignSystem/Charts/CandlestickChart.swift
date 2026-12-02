import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// Port of src/features/charts/candlestick and its platform candle endpoint.
struct ChartPriceIndicator {
  let label: String
  let price: Double
  let color: Color
}

struct CandlestickChart: View {
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  let candles: [ChartCandle]
  var loading: Bool
  var failed: Bool
  var onRetry: () -> Void
  var onLoadHistory: () -> Void
  var snapSignal: Int
  private let symbol: String
  let accent: Color
  let background: Color
  private let currency: NativeCurrency?
  private let indicators: [ChartPriceIndicator]
  @Binding var displayedPrice: Double?
  @Binding var displayedChange: Double?
  @Binding var isInspecting: Bool

  init(candles: [ChartCandle], symbol: String, accent: Color, background: Color,
       loading: Bool = false, failed: Bool = false, onRetry: @escaping () -> Void = {},
       onLoadHistory: @escaping () -> Void = {},
       displayedPrice: Binding<Double?> = .constant(nil),
       displayedChange: Binding<Double?> = .constant(nil),
       isInspecting: Binding<Bool> = .constant(false),
       currency: NativeCurrency? = nil,
       indicators: [ChartPriceIndicator] = [], snapSignal: Int = 0) {
    self.candles = candles
    self.loading = loading
    self.failed = failed
    self.onRetry = onRetry
    self.onLoadHistory = onLoadHistory
    self.snapSignal = snapSignal
    self.symbol = symbol
    self.accent = accent
    self.background = background
    self.currency = currency
    self.indicators = indicators
    self._displayedPrice = displayedPrice
    self._displayedChange = displayedChange
    self._isInspecting = isInspecting
  }

  @State private var width: CGFloat = 9
  @State private var zoomStart: CGFloat?
  @State private var offset: CGFloat = 0
  @State private var panStart: CGFloat?
  @State private var selected: Int?
  @State private var crosshairY: CGFloat = 0
  @State private var inertia: Task<Void, Never>?
  // src/features/charts/candlestick/components/CandlestickChart.tsx:382-383 uses Skia.Color.
  private let green = Color(srgbHex: 0x00CC4B)
  private let red = Color(srgbHex: 0xFA5343)
  // src/features/charts/candlestick/components/CandlestickChart.tsx:497,534.
  private var grid: Color { accent.reinterpretedAsSRGB().opacity(0.12) }
  private var volume: Color { accent.reinterpretedAsSRGB().opacity(0.24) }
  var body: some View {
    VStack(spacing: 0) {
      GeometryReader { geometry in
        let size = geometry.size
        let plotHeight = max(1, size.height - 33)
        let axisWidth = candles.last.map { candle -> CGFloat in
          let font = UIFont(name: "SFRounded-Bold", size: 11) ?? .systemFont(ofSize: 11, weight: .bold)
          return (price(candle.close) as NSString).size(withAttributes: [.font: font, .kern: 0.56]).width + 20
        } ?? 75
        let plotWidth = max(1, size.width - axisWidth)
        ZStack {
          if !candles.isEmpty {
            chart(size: CGSize(width: size.width, height: plotHeight), plotWidth: plotWidth)
              .frame(height: size.height, alignment: .top)
              .overlay {
                CandleGestures(
                  pan: { state, translation, velocity in
                    switch state {
                    case .began:
                      inertia?.cancel()
                      panStart = offset
                    case .changed:
                      moveOffset((panStart ?? offset) + translation, plotWidth: plotWidth, isPan: true)
                    case .ended:
                      panStart = nil
                      startInertia(velocity: velocity, plotWidth: plotWidth)
                    case .cancelled, .failed:
                      panStart = nil
                    default: break
                    }
                  },
                  pinch: { state, scale in
                    switch state {
                    case .began:
                      inertia?.cancel()
                      zoomStart = width
                    case .changed:
                      let oldWidth = width
                      width = min(20, max(2, (zoomStart ?? width) * scale))
                      guard width != oldWidth else { return }
                      offset = clampOffset(offset * width / oldWidth, plotWidth: plotWidth)
                      requestHistoryIfNeeded(plotWidth: plotWidth)
                    case .ended, .cancelled, .failed: zoomStart = nil
                    default: break
                    }
                  },
                  press: { state, location in
                    switch state {
                    case .began:
                      inertia?.cancel()
                      UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                      selectCandle(at: location, plotWidth: plotWidth)
                    case .changed:
                      selectCandle(at: location, plotWidth: plotWidth)
                    case .ended:
                      UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                      selected = nil
                    case .cancelled, .failed: selected = nil
                    default: break
                    }
                  }
                )
              }
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(symbol)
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
            Button(L.t("expanded_state.chart.no_chart_data") + " · " + L.t("sports.retry"), action: onRetry)
              .font(.system(size: 13, weight: .semibold)).foregroundStyle(accent)
          } else {
            RText("􀋪  " + L.t("expanded_state.chart.no_chart_data"), .body17, weight: .heavy, token: .labelQuaternary)
          }
        // CandlestickChart.tsx:1888,2055 centers the empty state in the plot,
        // excluding the 13pt axis, 10pt gap and 16pt bottom inset.
        }.frame(width: size.width, height: candles.isEmpty ? max(0, size.height - 39) : size.height)
          .frame(width: size.width, height: size.height, alignment: .top)
      }
      .frame(height: 286)
      .overlay(alignment: .top) {
        if let selected, candles.indices.contains(selected) {
          candleCard(candles[selected])
            .frame(height: 75)
            .offset(y: -95)
            .transition(.opacity.combined(with: .scale(scale: 1.02)))
        }
      }
      .animation(.timingCurve(0.25, 0.46, 0.45, 0.94, duration: 0.16), value: selected != nil)
    }
    .background(background)
    .onChange(of: selected) { old, new in
      if old != nil && new != nil && old != new { UISelectionFeedbackGenerator().selectionChanged() }
      publishPrice()
    }
    .onDisappear { inertia?.cancel(); isInspecting = false }
    .onChange(of: scenePhase) { _, phase in if phase != .active { inertia?.cancel() } }
    .onChange(of: snapSignal) { _, _ in inertia?.cancel(); offset = 0 }
    .onChange(of: candles, initial: true) { old, new in
      if let selected, old.indices.contains(selected) {
        self.selected = new.firstIndex { $0.date == old[selected].date }
      }
      publishPrice()
    }
  }

  private var accessibilityValue: String {
    guard let candle = selected.flatMap({ candles.indices.contains($0) ? candles[$0] : nil }) ?? candles.last else { return L.t("expanded_state.chart.no_chart_data") }
    return "\(candle.date.formatted(date: .abbreviated, time: .shortened)), \(L.t("expanded_state.chart.candlestick.candle_field_labels.o")) \(price(candle.open)), \(L.t("expanded_state.chart.candlestick.candle_field_labels.h")) \(price(candle.high)), \(L.t("expanded_state.chart.candlestick.candle_field_labels.l")) \(price(candle.low)), \(L.t("expanded_state.chart.candlestick.candle_field_labels.c")) \(price(candle.close)), \(L.t("expanded_state.chart.candlestick.candle_field_labels.v")) \(candle.volume.formatted())"
  }

  private func candleCard(_ candle: Candle) -> some View {
    HStack(alignment: .top) {
      VStack(alignment: .leading, spacing: 3) {
        Text(candle.date.formatted(date: .abbreviated, time: .shortened).uppercased())
        Text("\(L.t("expanded_state.chart.candlestick.candle_field_labels.o"))  \(price(candle.open))")
        Text("\(L.t("expanded_state.chart.candlestick.candle_field_labels.c"))  \(price(candle.close))  \(candle.open == 0 ? 0 : (candle.close / candle.open - 1) * 100, specifier: "%+.2f")%")
          .foregroundStyle(candle.close >= candle.open ? RColor.candleGain : RColor.candleLoss)
      }
      Spacer()
      VStack(alignment: .trailing, spacing: 3) {
        Text("\(price(candle.high))  \(L.t("expanded_state.chart.candlestick.candle_field_labels.h"))")
        Text("\(price(candle.low))  \(L.t("expanded_state.chart.candlestick.candle_field_labels.l"))")
        Text("\(candle.volume.formatted(.number.notation(.compactName)))  \(L.t("expanded_state.chart.candlestick.candle_field_labels.v"))")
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
    let low = min(visible.lazy.map(\.low).min() ?? 0, indicators.lazy.map(\.price).min() ?? .infinity)
    let high = max(visible.lazy.map(\.high).max() ?? 1, indicators.lazy.map(\.price).max() ?? -.infinity)
    let range = high - low == 0 ? max(abs(high) * 0.01, 0.00000001) : high - low
    let minPrice = low - range * 0.1
    let maxPrice = high + range * 0.1
    let candleHeight = size.height * 0.825
    let maxVolume = visible.lazy.map(\.volume).max() ?? 0
    let origin = plotWidth - CGFloat(candles.count) * stride + offset
    func x(_ index: Int) -> CGFloat { origin + CGFloat(index) * stride + width / 2 }
    func y(_ price: Double) -> CGFloat { candleHeight * (1 - CGFloat((price - minPrice) / (maxPrice - minPrice))) }
    let indicatorFont = UIFont(name: RainbowWeight.bold.rawValue, size: 11) ?? .systemFont(ofSize: 11, weight: .bold)
    let textAttributes: [NSAttributedString.Key: Any] = [.font: indicatorFont, .kern: 0.56]
    let indicatorPositions: [(indicator: ChartPriceIndicator, text: String, labelWidth: CGFloat, bubbleWidth: CGFloat, priceY: CGFloat, bubbleY: CGFloat)] = {
      var positions: [(indicator: ChartPriceIndicator, text: String, labelWidth: CGFloat, bubbleWidth: CGFloat, priceY: CGFloat, bubbleY: CGFloat)] = []
      for indicator in indicators.filter({ $0.price.isFinite && $0.price != 0 }).sorted(by: { $0.price > $1.price }) {
        let priceY = y(indicator.price)
        guard priceY >= 0, priceY <= candleHeight else { continue }
        let bubbleY = positions.last.map { max(priceY, $0.bubbleY + 24) } ?? priceY
        let text = price(indicator.price)
        let labelWidth = (indicator.label as NSString).size(withAttributes: textAttributes).width
        let bubbleWidth = labelWidth + 3 + (text as NSString).size(withAttributes: textAttributes).width + 12
        positions.append((indicator, text, labelWidth, bubbleWidth, priceY, bubbleY))
      }
      return positions
    }()
    let maximumBubbleWidth = indicatorPositions.map(\.bubbleWidth).max() ?? 0
    let chartEndX = size.width - (size.width - plotWidth - 40)
    let timeFormatter = DateFormatter()
    let hour12 = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") == true
    timeFormatter.dateFormat = hour12 ? "hh:mm a MMM dd, yyyy" : "HH:mm MMM dd, yyyy"
    return Canvas { context, _ in
      var gridPath = Path()
      for i in 0...3 {
        let lineY = size.height * CGFloat(i) / 4
        gridPath.move(to: CGPoint(x: 0, y: lineY)); gridPath.addLine(to: CGPoint(x: size.width, y: lineY))
        let value = minPrice + Double(1 - lineY / candleHeight) * (maxPrice - minPrice)
        context.draw(Text(price(value)).font(.custom("SFRounded-Bold", size: 11)).tracking(0.56).foregroundColor(accent.reinterpretedAsSRGB().opacity(0.5)), at: CGPoint(x: plotWidth + 12, y: lineY + (i == 0 ? 7 : 0)), anchor: .leading)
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
      for position in indicatorPositions {
        let bubbleRight = 8 + position.bubbleWidth
        let reach = chartEndX - bubbleRight
        var line = Path()
        line.move(to: CGPoint(x: bubbleRight, y: position.bubbleY))
        if reach <= 0.001 {
          line.addLine(to: CGPoint(x: chartEndX, y: position.priceY))
        } else if abs(position.priceY - position.bubbleY) <= 0.001 {
          line.addLine(to: CGPoint(x: chartEndX, y: position.bubbleY))
        } else {
          let anchorReach = min(reach, max(44, 24 + maximumBubbleWidth - position.bubbleWidth))
          let third = anchorReach / 3
          line.addCurve(to: CGPoint(x: bubbleRight + anchorReach, y: position.priceY),
                        control1: CGPoint(x: bubbleRight + third, y: position.bubbleY),
                        control2: CGPoint(x: bubbleRight + 2 * third, y: position.priceY))
          if bubbleRight + anchorReach < chartEndX { line.addLine(to: CGPoint(x: chartEndX, y: position.priceY)) }
        }
        context.stroke(line, with: .linearGradient(Gradient(colors: [position.indicator.color.reinterpretedAsSRGB().opacity(0.4), position.indicator.color.reinterpretedAsSRGB().opacity(0)]), startPoint: CGPoint(x: chartEndX - 80, y: position.priceY), endPoint: CGPoint(x: chartEndX, y: position.priceY)), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
      }
      for position in indicatorPositions {
        let rect = CGRect(x: 8, y: position.bubbleY - 9, width: position.bubbleWidth, height: 18)
        let bubble = Path(roundedRect: rect, cornerRadius: 9)
        if colorScheme == .dark {
          context.drawLayer { layer in
            layer.addFilter(.shadow(color: background.opacity(0.48), radius: 5, x: 0, y: 4))
            layer.fill(bubble, with: .color(background.opacity(0.48)))
          }
          context.drawLayer { layer in
            layer.addFilter(.shadow(color: background.opacity(0.48), radius: 5, x: 0, y: -4))
            layer.fill(bubble, with: .color(background.opacity(0.48)))
          }
        }
        context.fill(bubble, with: .color(position.indicator.color.reinterpretedAsSRGB().opacity(0.24)))
        if colorScheme == .dark {
          context.stroke(Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 8.5), with: .color(position.indicator.color.reinterpretedAsSRGB().opacity(0.15)), lineWidth: 1)
        }
        let font = Font.custom(RainbowWeight.bold.rawValue, size: 11)
        context.draw(Text(position.indicator.label).font(font).tracking(0.56).foregroundColor(position.indicator.color.reinterpretedAsSRGB()),
                     at: CGPoint(x: 14, y: position.bubbleY), anchor: .leading)
        context.draw(Text(position.text).font(font).tracking(0.56).foregroundColor(position.indicator.color.reinterpretedAsSRGB()),
                     at: CGPoint(x: 17 + position.labelWidth, y: position.bubbleY), anchor: .leading)
      }
      if let last = candles.last, y(last.close) >= 0, y(last.close) <= size.height {
        var line = Path(); line.move(to: CGPoint(x: 0, y: y(last.close))); line.addLine(to: CGPoint(x: plotWidth, y: y(last.close)))
        context.stroke(line, with: .color((last.close >= last.open ? green : red).opacity(0.4)), lineWidth: 1)
      }
      if let selected, (start...end).contains(selected) {
        let cx = x(selected), cy = min(size.height, max(0, crosshairY))
        var lines = Path(); lines.move(to: CGPoint(x: cx, y: 0)); lines.addLine(to: CGPoint(x: cx, y: size.height)); lines.move(to: CGPoint(x: 0, y: cy)); lines.addLine(to: CGPoint(x: plotWidth, y: cy))
        context.stroke(lines, with: .color(.white.opacity(0.6)), style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
        context.fill(Path(ellipseIn: CGRect(x: cx - 3, y: cy - 3, width: 6, height: 6)), with: .color(.white))
      }
      context.draw(Text(timeFormatter.string(from: candles[start].date)).font(.custom("SFRounded-Bold", size: 11)).tracking(0.56).foregroundColor(accent.opacity(0.5)), at: CGPoint(x: 16, y: size.height + 10), anchor: .topLeading)
      context.draw(Text(timeFormatter.string(from: candles[end].date)).font(.custom("SFRounded-Bold", size: 11)).tracking(0.56).foregroundColor(accent.opacity(0.5)), at: CGPoint(x: size.width - 16, y: size.height + 10), anchor: .topTrailing)
    }
    .overlay(alignment: .topLeading) {
      if let last = candles.last, y(last.close) >= 0, y(last.close) <= size.height {
        let color = last.close >= last.open ? green : red
        Text(price(last.close))
          .font(.custom("SFRounded-Bold", size: 11)).tracking(0.56)
          .foregroundStyle(color)
          .padding(.horizontal, 5)
          .frame(height: 18)
          .background(color.opacity(0.24), in: Capsule())
          .overlay(Capsule().stroke(color.opacity(0.15), lineWidth: 1))
          .fixedSize()
          .offset(x: plotWidth + 12, y: y(last.close) - 9)
          .animation(.interpolatingSpring(mass: 0.1, stiffness: 50, damping: 50), value: last.close)
          .allowsHitTesting(false)
      }
    }
  }

  private func moveOffset(_ value: CGFloat, plotWidth: CGFloat, isPan: Bool = false) {
    let next = clampOffset(value, plotWidth: plotWidth)
    let previous = offset
    guard next != previous else { return }
    offset = next
    guard isPan else { return }
    let maximum = clampOffset(.greatestFiniteMagnitude, plotWidth: plotWidth)
    if (next == 0 || next == maximum), previous != panStart {
      UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    } else {
      requestHistoryIfNeeded(plotWidth: plotWidth)
    }
  }

  private func requestHistoryIfNeeded(plotWidth: CGFloat) {
    let remaining = CGFloat(candles.count) * width * (1 + 3.4 / 12) - plotWidth - offset
    if remaining < UIScreen.main.bounds.width * 4 { onLoadHistory() }
  }

  private func startInertia(velocity: CGFloat, plotWidth: CGFloat) {
    guard abs(velocity) > 100 else { return }
    inertia?.cancel()
    inertia = Task { @MainActor in
      var speed = velocity
      var previous = CACurrentMediaTime()
      while !Task.isCancelled && abs(speed) > 1 {
        do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
        let now = CACurrentMediaTime()
        let elapsed = min(now - previous, 0.05)
        previous = now
        let before = offset
        moveOffset(offset + speed * CGFloat(elapsed), plotWidth: plotWidth)
        if offset == before { break }
        speed *= CGFloat(pow(0.9975, elapsed * 1000))
      }
    }
  }

  private func selectCandle(at location: CGPoint, plotWidth: CGFloat) {
    guard !candles.isEmpty else { return }
    let stride = width * (1 + 3.4 / 12)
    let origin = plotWidth - CGFloat(candles.count) * stride + offset
    crosshairY = location.y
    selected = min(candles.count - 1, max(0, Int((location.x - origin) / stride)))
  }

  private func clampOffset(_ value: CGFloat, plotWidth: CGFloat) -> CGFloat {
    min(max(0, CGFloat(candles.count) * width * (1 + 3.4 / 12) - plotWidth), max(0, value))
  }

  private func price(_ value: Double) -> String {
    AmountFormatting.candlestickPrice(value, currency: currency ?? .selected)
  }


  private func publishPrice() {
    let active = selected.flatMap { candles.indices.contains($0) ? candles[$0] : nil }
    let candle = active ?? candles.last
    displayedPrice = candle?.close
    displayedChange = candle.flatMap { $0.open == 0 ? nil : ($0.close / $0.open - 1) * 100 }
    isInspecting = active != nil
  }

}

private struct CandleGestures: UIViewRepresentable {
  let pan: (UIGestureRecognizer.State, CGFloat, CGFloat) -> Void
  let pinch: (UIGestureRecognizer.State, CGFloat) -> Void
  let press: (UIGestureRecognizer.State, CGPoint) -> Void

  func makeCoordinator() -> Coordinator { Coordinator(pan: pan, pinch: pinch, press: press) }
  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    let pan = CandlePan(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
    pan.maximumNumberOfTouches = 1
    let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
    let press = CandlePress(target: context.coordinator, action: #selector(Coordinator.handlePress(_:)))
    press.minimumPressDuration = 0.16
    press.allowableMovement = 10000
    press.numberOfTouchesRequired = 1
    for recognizer in [pan, pinch, press] as [UIGestureRecognizer] {
      recognizer.cancelsTouchesInView = false
      view.addGestureRecognizer(recognizer)
    }
    return view
  }
  func updateUIView(_ view: UIView, context: Context) {
    context.coordinator.pan = pan
    context.coordinator.pinch = pinch
    context.coordinator.press = press
  }

  final class Coordinator: NSObject {
    var pan: (UIGestureRecognizer.State, CGFloat, CGFloat) -> Void
    var pinch: (UIGestureRecognizer.State, CGFloat) -> Void
    var press: (UIGestureRecognizer.State, CGPoint) -> Void
    init(pan: @escaping (UIGestureRecognizer.State, CGFloat, CGFloat) -> Void,
         pinch: @escaping (UIGestureRecognizer.State, CGFloat) -> Void,
         press: @escaping (UIGestureRecognizer.State, CGPoint) -> Void) {
      self.pan = pan; self.pinch = pinch; self.press = press
    }
    @objc func handlePan(_ gesture: CandlePan) {
      pan(gesture.state, gesture.translation(in: gesture.view).x, gesture.velocity(in: gesture.view).x)
    }
    @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) { pinch(gesture.state, gesture.scale) }
    @objc func handlePress(_ gesture: CandlePress) { press(gesture.state, gesture.location(in: gesture.view)) }
  }
}

private final class CandlePan: UIPanGestureRecognizer {
  private var start: CGPoint?
  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    if start == nil, let touch = touches.first { start = touch.location(in: view) }
    if (event.allTouches?.count ?? touches.count) > 1 { state = .failed; return }
    super.touchesBegan(touches, with: event)
  }
  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
    if state == .possible, let start, let point = touches.first?.location(in: view) {
      if abs(point.y - start.y) > 12 { state = .failed; return }
      if abs(point.x - start.x) > 4 {
        super.touchesMoved(touches, with: event)
        if state == .possible { state = .began }
        return
      }
      return
    }
    super.touchesMoved(touches, with: event)
  }
  override func reset() { start = nil; super.reset() }
}

private final class CandlePress: UILongPressGestureRecognizer {
  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
    if let point = touches.first?.location(in: view), let view, !view.bounds.contains(point) {
      state = state == .possible ? .failed : .cancelled
      return
    }
    super.touchesMoved(touches, with: event)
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

