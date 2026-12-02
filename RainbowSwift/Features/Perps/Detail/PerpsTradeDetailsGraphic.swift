// Port of src/features/perps/screens/perps-trade-details-sheet/TradeDetailsGraphic.tsx
// Also ports perps-trade-details-sheet/PerspectiveGrid.tsx and FloatingSparks.tsx.
import SwiftUI

struct PerpsTradeDetailsGraphic: View {
  let trade: PerpsTrade
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @State private var sparks = (0..<12).map { _ in Spark() }

  private struct Spark {
    let distance = CGFloat(Int.random(in: 168...328))
    var start: Date?
    var duration: Double = 1
  }

  @MainActor private func animateSpark(_ index: Int) async {
    // RN FloatingSparks.tsx:169-187 schedules each spark's idle, travel, and reset cycles.
    do {
      try await Task.sleep(nanoseconds: UInt64(Int.random(in: 0...7500)) * 1_000_000)
      while !Task.isCancelled {
        try await Task.sleep(nanoseconds: UInt64(Int.random(in: 0...900)) * 1_000_000)
        let duration = Int.random(in: 2400...5200)
        sparks[index].duration = Double(duration) / 1000
        sparks[index].start = Date()
        try await Task.sleep(nanoseconds: UInt64(duration) * 1_000_000)
        sparks[index].start = nil
        try await Task.sleep(nanoseconds: UInt64(Int.random(in: 300...1400)) * 1_000_000)
      }
    } catch {
      sparks[index].start = nil
    }
  }

  private enum Outcome { case loss, profit, info }
  private var outcome: Outcome {
    switch trade.executionType {
    case .longLiquidated, .shortLiquidated, .stopLossExecuted: .loss
    case .takeProfitExecuted: .profit
    case .longClosed, .shortClosed: perpsDecimal(trade.fill.closedPnl) < 0 ? .loss : .profit
    case .longOpened, .shortOpened: .info
    }
  }
  private var accent: Color {
    switch outcome {
    case .loss: Color.red50
    case .profit: RColor.Polymarket.wonDark
    case .info: RColor.Perps.tradeInfo
    }
  }
  private var glow: Color {
    switch outcome {
    case .loss: Color.red50
    case .profit: RColor.Perps.tradePositive
    case .info: RColor.Perps.tradeInfoHighlight
    }
  }
  private var topGradient: Color {
    switch outcome {
    case .loss: Color.red50
    case .profit: RColor.Perps.tradePositive
    case .info: RColor.Perps.tradeInfoHighlight
    }
  }
  private var bottomGradient: Color {
    switch outcome {
    case .loss: RColor.Perps.tradeLossHighlight
    case .profit: RColor.Perps.tradeProfitHighlight
    case .info: RColor.Perps.tradeInfoHighlight
    }
  }


  var body: some View {
    GeometryReader { geometry in
      TimelineView(.animation(paused: outcome == .info || scenePhase != .active)) { timeline in
        Canvas { context, size in
          let width = size.width
          let dark = colorScheme == .dark
          // src/features/perps/screens/perps-trade-details-sheet/TradeDetailsGraphic.tsx:75-142, Skia.
          let background = (dark ? RColor.browserCardNoImage : .white).reinterpretedAsSRGB()
          if dark {
            let rect = Path(CGRect(x: 0, y: 0, width: width, height: 175))
            context.fill(rect, with: .linearGradient(Gradient(colors: [topGradient.reinterpretedAsSRGB().opacity(0.03), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: 143)))
            context.fill(rect, with: .linearGradient(Gradient(colors: [.clear, bottomGradient.reinterpretedAsSRGB().opacity(0.2)]), startPoint: CGPoint(x: 0, y: 32), endPoint: CGPoint(x: 0, y: 175)))
          }
          if outcome != .info {
            let positions: [CGFloat] = [4, 10, 11, 22, 35, 48, 60, 72, 78, 80, 88, 95]
            for (index, position) in positions.enumerated() {
              guard let start = sparks[index].start else { continue }
              let progress = CGFloat(min(max(timeline.date.timeIntervalSince(start) / sparks[index].duration, 0), 1))
              let y = outcome == .loss ? -8 + progress * sparks[index].distance : 183 - progress * sparks[index].distance
              let radius = 4 * (1 - 0.9 * progress)
              var sparkContext = context
              sparkContext.addFilter(.blur(radius: 2 * (1 - 0.9 * progress)))
              sparkContext.fill(Path(ellipseIn: CGRect(x: width * position / 100 - radius, y: y - radius, width: radius * 2, height: radius * 2)), with: .color(accent.reinterpretedAsSRGB().opacity(0.4 * (1 - progress))))
            }
          }
          context.fill(Path(CGRect(x: 0, y: 175, width: width, height: 70)), with: .color(background))
          var grid = Path()
          let gridWidth = width + 164
          for i in 0..<6 {
            let t = CGFloat(i) / 5
            let y = 175 + 70 * pow(1 - t, 1.5)
            grid.move(to: CGPoint(x: -82, y: y))
            grid.addLine(to: CGPoint(x: width + 82, y: y))
          }
          for i in 0..<10 {
            let bottom = gridWidth * CGFloat(i) / 9
            let top = bottom + (gridWidth / 2 - bottom) * (70 / 170)
            grid.move(to: CGPoint(x: bottom - 82, y: 245))
            grid.addLine(to: CGPoint(x: top - 82, y: 175))
          }
          context.stroke(grid, with: .color((dark ? RColor.Perps.graphicGridDark : RColor.Perps.graphicGridLight).reinterpretedAsSRGB()), lineWidth: 4 / 3)
          context.fill(Path(CGRect(x: 0, y: 175, width: width, height: 70)), with: .linearGradient(Gradient(colors: [.clear, background]), startPoint: CGPoint(x: 0, y: 210), endPoint: CGPoint(x: 0, y: 245)))
          if dark {
            context.fill(Path(CGRect(x: 0, y: 175, width: width, height: 70)), with: .linearGradient(Gradient(colors: [glow.reinterpretedAsSRGB().opacity(0.08), .clear]), startPoint: CGPoint(x: 0, y: 175), endPoint: CGPoint(x: 0, y: 245)))
          }
          var blurContext = context
          blurContext.addFilter(.blur(radius: 24))
          blurContext.fill(Path(ellipseIn: CGRect(x: width / 2 - 125, y: 8, width: 250, height: 150)), with: .color(accent.reinterpretedAsSRGB().opacity(0.1)))
        }
        .frame(width: geometry.size.width, height: 245)
      }
    }
    .frame(height: 245)
    .clipped()
    .task(id: outcome != .info && scenePhase == .active) {
      guard outcome != .info, scenePhase == .active else { return }
      await withTaskGroup(of: Void.self) { group in
        for index in sparks.indices {
          group.addTask { await animateSpark(index) }
        }
      }
    }
    .accessibilityHidden(true)
  }
}
