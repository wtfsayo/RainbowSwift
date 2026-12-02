import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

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


struct ChartPoint: Equatable {
  let timestamp: Double
  let value: Double

  init(timestamp: Double, value: Double) {
    self.timestamp = timestamp
    self.value = value
  }

}

struct AssetLineChart: View {
  let points: [ChartPoint]
  let color: Color
  let background: Color
  let valueFormatter: (Double) -> String
  let emptyText: String
  let spinnerImage: String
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
       valueFormatter: @escaping (Double) -> String, emptyText: String, spinnerImage: String,
       selectedPoint: Binding<ChartPoint?>,
       loading: Bool = false, showExtremes: Bool = true, showEndpoint: Bool = true,
       valueDomain: ClosedRange<Double>? = nil, timeDomain: ClosedRange<Double>? = nil,
       excludeZero: Bool = true, lineWidth: CGFloat = 3.5) {
    self.points = points
    self.color = color
    self.background = background
    self.valueFormatter = valueFormatter
    self.emptyText = emptyText
    self.spinnerImage = spinnerImage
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
            // react-native-animated-charts/src/charts/linear/ChartDot.tsx:182 suppresses the test pulse.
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
             let low = points.lazy.filter({ !excludeZero || $0.value != 0 }).min(by: { $0.value < $1.value }),
             let high = points.lazy.filter({ !excludeZero || $0.value != 0 }).max(by: { $0.value < $1.value }),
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
          ChartScrubGesture { state, location in
            guard let location else {
              if state == .ended { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
              selectedPoint = nil
              scrubPosition = nil
              pulseStart = Date()
              return
            }
            let width = chartRect.width
            let raw = location.x
            let x = raw < 30 ? max(3 * raw - 60, 0) : width - raw < 30 ? min(30 + 2 * raw - width, width) : raw
            if scrubPosition == nil { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
            let cursor = min(max(x, 0), width)
            scrubPosition = cursor
            let data = line.interpolated
            guard let first = data.first, let last = data.last, last.timestamp >= first.timestamp else { return }
            let domain = timeDomain ?? (first.timestamp...last.timestamp)
            let time = domain.lowerBound + (domain.upperBound - domain.lowerBound) * Double(cursor / width)
            selectedPoint = points.lazy.filter { !excludeZero || $0.value != 0 }
              .min { abs($0.timestamp - time) < abs($1.timestamp - time) }
          }
        }
      } else if loading {
        Color.clear
      } else {
        RText(emptyText, .body17, weight: .heavy, token: .labelQuaternary)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .overlay {
      if loading && showLoadingSpinner {
        Image(spinnerImage)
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
      // RN value-chart/LineChart.tsx:154 delays the loading spinner.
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
  let domain: ClosedRange<Double>
  let valueFormatter: (Double) -> String
  @State private var selectedX: CGFloat?
  @State private var selectedTime: Double?

  var body: some View {
    let all = series.flatMap(\.points)
    if let first = all.map(\.timestamp).min(), let last = all.map(\.timestamp).max(),
       first < last {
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
                    RText(valueFormatter(point.value), .caption13, weight: .heavy, color: item.color)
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
              // PolymarketChartManager.ts:746,805-825 draws four grid lines, excluding the bottom edge.
              for i in 0..<4 {
                let y = rect.height * CGFloat(i) / 4
                var grid = Path()
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: rect.width, y: y))
                context.stroke(grid, with: .color(RForeground.separatorSecondary.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light)).reinterpretedAsSRGB()), lineWidth: 1)
                let value = domain.upperBound - (domain.upperBound - domain.lowerBound) * Double(i) / 4
                context.draw(Text(valueFormatter(value))
                  .font(.system(size: 10, weight: .medium)).foregroundColor(RForeground.labelTertiary.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light)).reinterpretedAsSRGB()),
                  at: CGPoint(x: rect.width + 12, y: y), anchor: .leading)
              }
              let format = Date.FormatStyle().month(.abbreviated).day().hour().minute()
              context.draw(Text(Date(timeIntervalSince1970: first).formatted(format))
                .font(.system(size: 10)).foregroundColor(RForeground.labelTertiary.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light)).reinterpretedAsSRGB()),
                at: CGPoint(x: 16, y: rect.height + 10), anchor: .topLeading)
              context.draw(Text(Date(timeIntervalSince1970: last).formatted(format))
                .font(.system(size: 10)).foregroundColor(RForeground.labelTertiary.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light)).reinterpretedAsSRGB()),
                at: CGPoint(x: geometry.size.width - 16, y: rect.height + 10), anchor: .topTrailing)
              for item in series where item.points.count > 1 {
                let line = AssetChartLine(points: item.points, valueDomain: domain,
                                          timeDomain: first...last, excludeZero: false)
                let positions = line.positions(in: rect)
                // src/features/charts/line/LineSeries.ts:131,729.
                let graphicsColor = item.color.reinterpretedAsSRGB()
                context.stroke(line.path(positions: positions), with: .color(graphicsColor),
                               style: StrokeStyle(lineWidth: 3.25, lineCap: .round, lineJoin: .round))
                if let end = positions.last {
                  context.fill(Path(ellipseIn: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8)),
                               with: .color(graphicsColor))
                }
                if let x = selectedX, let y = line.y(at: x, positions: positions) {
                  context.fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 3, width: 6, height: 6)),
                               with: .color(graphicsColor))
                }
              }
              if let x = selectedX {
                var crosshair = Path()
                crosshair.move(to: CGPoint(x: x, y: 0)); crosshair.addLine(to: CGPoint(x: x, y: rect.height))
                context.stroke(crosshair, with: .color(.white.opacity(0.25)), lineWidth: 2)
              }
            }
            ChartScrubGesture(duration: 0.16, cancelsOutside: true) { state, location in
              guard let location else {
                if state == .ended { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
                selectedX = nil
                selectedTime = nil
                return
              }
              if selectedX == nil { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
              let x = min(max(location.x, 0), rect.width)
              let time = first + (last - first) * Double(x / rect.width)
              let nearest = all.min { abs($0.timestamp - time) < abs($1.timestamp - time) }?.timestamp
              if nearest != selectedTime, nearest != nil { UISelectionFeedbackGenerator().selectionChanged() }
              selectedX = x
              selectedTime = nearest
            }
          }
        }
      }
    }
  }
}

private struct ChartScrubGesture: UIViewRepresentable {
  var duration: TimeInterval = 0.06
  var cancelsOutside = false
  let update: (UIGestureRecognizer.State, CGPoint?) -> Void
  func makeCoordinator() -> Coordinator { Coordinator(update: update) }
  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    let recognizer = DirectionalChartPress(target: context.coordinator, action: #selector(Coordinator.handle(_:)))
    recognizer.minimumPressDuration = duration
    recognizer.allowableMovement = cancelsOutside ? 10000 : 100000
    recognizer.numberOfTouchesRequired = 1
    recognizer.cancelsTouchesInView = false
    recognizer.delegate = context.coordinator
    recognizer.cancelsOutside = cancelsOutside
    recognizer.activateOnHorizontalMove = !cancelsOutside
    view.addGestureRecognizer(recognizer)
    return view
  }
  func updateUIView(_ view: UIView, context: Context) { context.coordinator.update = update }
  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    var update: (UIGestureRecognizer.State, CGPoint?) -> Void
    init(update: @escaping (UIGestureRecognizer.State, CGPoint?) -> Void) { self.update = update }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
      false
    }
    @objc func handle(_ recognizer: UILongPressGestureRecognizer) {
      switch recognizer.state {
      case .began, .changed: update(recognizer.state, recognizer.location(in: recognizer.view))
      case .ended, .cancelled, .failed: update(recognizer.state, nil)
      default: break
      }
    }
  }
}

private final class DirectionalChartPress: UILongPressGestureRecognizer {
  var cancelsOutside = false
  var activateOnHorizontalMove = false
  private var origin: CGPoint?

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    if origin == nil, let touch = touches.first { origin = touch.location(in: view) }
    super.touchesBegan(touches, with: event)
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
    guard let touch = touches.first, let view, let origin else {
      super.touchesMoved(touches, with: event)
      return
    }
    let point = touch.location(in: view)
    if cancelsOutside && !view.bounds.contains(point) {
      state = state == .possible ? .failed : .cancelled
      return
    }
    if state == .possible {
      let dx = abs(point.x - origin.x), dy = abs(point.y - origin.y)
      if dy > 4 && dy > dx {
        state = .failed
        return
      }
      if activateOnHorizontalMove && dx > 4 && dx > dy {
        state = .began
        return
      }
    }
    super.touchesMoved(touches, with: event)
  }

  override func reset() {
    origin = nil
    super.reset()
  }
}

struct AssetChartLine {
  let points: [ChartPoint]
  var valueDomain: ClosedRange<Double>? = nil
  var timeDomain: ClosedRange<Double>? = nil
  var excludeZero = true

  var interpolated: [ChartPoint] {
    let data = points.filter { !excludeZero || $0.value != 0 }
    guard let result = ChartSampler.sample(data, x: \.timestamp, y: \.value,
      make: { ChartPoint(timestamp: $0, value: $1) }, tangentPolicy: .simultaneous) else { return data }
    let extremes = [data.max { $0.value < $1.value }!, data.min { $0.value < $1.value }!]
      .sorted { $0.timestamp > $1.timestamp }
    var output: [ChartPoint] = []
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
    guard let low = data.map(\.value).min(), let high = data.map(\.value).max(),
          let first = data.first, let last = data.last, last.timestamp > first.timestamp else { return [] }
    let padding = max((high - low) * 0.005, low * 0.005)
    let lower = valueDomain?.lowerBound ?? low - padding
    let upper = valueDomain?.upperBound ?? high + padding
    let start = timeDomain?.lowerBound ?? first.timestamp
    let end = timeDomain?.upperBound ?? last.timestamp
    return data.map { point in
      let x = rect.minX + rect.width * CGFloat((point.timestamp - start) / (end - start))
      let y = upper == lower ? rect.midY : rect.maxY - rect.height * CGFloat((point.value - lower) / (upper - lower))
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



