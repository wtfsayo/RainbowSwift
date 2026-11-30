// Port of src/__swaps__/screens/Swap/components/SwapSlider.tsx
import SwiftUI
import UIKit

struct SwapAmountSlider: View {
  let fraction: Double
  let hasBalance: Bool
  let isBridging: Bool
  let icon: URL?
  let symbol: String
  let quoteUpdatedAt: Date?
  let assetColor: Color
  let staleOutput: Bool
  let onDraggingChanged: (Bool) -> Void
  let onChange: (Double) -> Void

  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @State private var dragging = false
  @State private var dragStart = 0.0
  @State private var position = 0.0
  @State private var overshoot = 0.0
  @State private var endpoint = 0
  @State private var quoteProgress = 0.0

  var body: some View {
    VStack(spacing: 14) {
      HStack(spacing: 6) {
        if !symbol.isEmpty { RainbowCoinIcon(icon: icon, symbol: symbol, size: 16) }
        HStack(spacing: 3) {
          if hasBalance { RText(L.t(isBridging ? "swap.modal_types.bridge" : "swap.modal_types.swap"), .sub15, weight: .bold, token: colorScheme == .dark ? .labelQuaternary : .labelTertiary) }
          TimelineView(.animation(paused: !staleOutput || scenePhase != .active)) { context in
            let pulse = staleOutput ? 0.75 + 0.25 * cos(context.date.timeIntervalSinceReferenceDate * .pi) : 1
            RText(hasBalance ? "\(Int((position * 100).rounded()))%" : L.t("swap.no_balance"), .sub15, weight: .heavy, token: .labelSecondary)
              .opacity((hasBalance && position > 0 && !staleOutput ? 1 : 0.2) * pulse)
          }
        }
        Spacer()
        
        Button(L.t("swap.max")) {
          guard hasBalance else { UINotificationFeedbackGenerator().notificationOccurred(.error); return }
          UIImpactFeedbackGenerator(style: .medium).impactOccurred()
          onChange(1)
        }
        .font(.custom(RainbowWeight.heavy.rawValue, size: 15))
        .foregroundStyle(hasBalance ? assetColor : RColor.labelSecondary.opacity(0.2))
        .padding(12)
        .contentShape(Rectangle())
        .padding(-12)
        .accessibilityLabel("Maximum swap amount")
      }
      GeometryReader { geometry in
        let width = geometry.size.width
        let usable = max(0, width - 16)
        HStack(spacing: 0) {
          RoundedRectangle(cornerRadius: 8).fill(assetColor.opacity(dragging ? 1 : 0.9))
            .frame(width: usable * CGFloat(position))
          RoundedRectangle(cornerRadius: 4).fill(colorScheme == .dark ? Color.white : RColor.grey80)
            .frame(width: 4, height: (dragging ? 16 : 10) * 5 / 6)
            .frame(width: 16)
          RoundedRectangle(cornerRadius: 8).fill(RColor.separatorSecondary)
        }
        .frame(height: dragging ? 16 : 10)
        .offset(x: CGFloat(overshoot * 0.75))
        .scaleEffect(x: CGFloat((dragging ? 1.025 : 1) + abs(overshoot) / max(Double(width), 1)), y: CGFloat((dragging ? 1.025 : 1) - abs(overshoot) / max(Double(width), 1) * 3))
        // SwapSlider.tsx:137-142,153; animationConfigs.ts:45.
        .animation(.interpolatingSpring(mass: 1.25, stiffness: 450, damping: 40), value: dragging)
        .frame(height: 16)
        .overlay(alignment: .trailing) {
          if let quoteUpdatedAt, !dragging {
            Capsule().fill(assetColor.opacity(0.55))
              .frame(width: max(0, usable * CGFloat(quoteProgress)), height: 2)
              .allowsHitTesting(false)
              .task(id: "\(quoteUpdatedAt.timeIntervalSinceReferenceDate)|\(scenePhase)") {
                while !Task.isCancelled {
                  quoteProgress = max(0, min(1, 1 - Date().timeIntervalSince(quoteUpdatedAt) / SwapRefreshPolicy.interval))
                  guard quoteProgress > 0, scenePhase == .active else { return }
                  do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                }
              }
          }
        }
        .contentShape(Rectangle().inset(by: -10))
        .gesture(DragGesture(minimumDistance: 0)
          .onChanged { gesture in
            if !dragging {
              dragging = true
              onDraggingChanged(true)
              dragStart = position
              endpoint = position >= 0.995 ? 1 : position < 0.005 ? -1 : 0
              UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
            let raw = dragStart + Double(gesture.translation.width / max(width, 1))
            let distance = min(80, abs(raw < 0 ? raw * Double(width) : max(0, raw - 1) * Double(width)))
            overshoot = (raw < 0 ? -1 : 1) * distance / (distance / 80 * 9 + 1)
            position = min(1, max(0, raw))
            let next = position >= 0.995 ? 1 : position < 0.005 ? -1 : 0
            if next != endpoint && next != 0 && hasBalance {
              UIImpactFeedbackGenerator(style: next == 1 ? .medium : .light).impactOccurred()
            }
            endpoint = next
          }
          .onEnded { gesture in
            let velocity = (gesture.predictedEndTranslation.width - gesture.translation.width) / 0.25
            var result = position
            if !hasBalance {
              if position > 0 { UINotificationFeedbackGenerator().notificationOccurred(.error) }
              result = 0
            } else if abs(velocity) > 100 && overshoot == 0 {
              let points = [0.0, 0.25, 0.5, 0.75, 1.0]
              result = velocity > 0 ? (points.first { $0 > position + 0.005 } ?? 1) : (points.last { $0 < position - 0.005 } ?? 0)
            } else if position >= 0.995 { result = 1 }
            else if position < 0.005 { result = 0 }
            // SwapSlider.tsx:225,231; animationConfigs.ts:49.
            withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 275, damping: 100)) {
              position = result
              overshoot = 0
            }
            dragging = false
            onDraggingChanged(false)
            if hasBalance { onChange(result) }
          })
        .accessibilityElement()
        .accessibilityLabel("Swap percentage")
        .accessibilityValue("\(Int((position * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
          guard hasBalance else { return }
          let change = direction == .increment ? 0.25 : -0.25
          onChange(min(1, max(0, position + change)))
        }
      }.frame(height: 16)
    }
    .padding(.horizontal, 20)
    .padding(.bottom, 20)
    .onAppear { position = fraction }
    .onChange(of: fraction) { _, value in if !dragging { position = value } }
  }
}
