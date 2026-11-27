// Port of src/features/perps/components/Slider/Slider.tsx
import SwiftUI
import UIKit

struct PerpsSlider: View {
  @Binding var value: Double
  var enabled = true
  var onSettle: ((Double) -> Void)? = nil
  var snapPoints: [Double] = [0, 0.25, 0.5, 0.75, 1]
  var accessibilityTitle: String? = nil
  @Environment(\.colorScheme) private var colorScheme
  @State private var startValue: Double?
  @State private var active = false
  @State private var overshoot: CGFloat = 0

  var body: some View {
    GeometryReader { geometry in
      let width = max(1, geometry.size.width)
      let progress = min(1, max(0, value))
      let height: CGFloat = active ? 14 : 10
      let filledWidth = max(0, (width - 16) * progress)
      HStack(spacing: 0) {
        Capsule().fill(perpsGreen).frame(width: filledWidth)
        Capsule().fill(colorScheme == .dark ? Color.white : Color(uiColor: UIColor(rnHex: 0x3B4253)))
          .frame(width: 4, height: height * 5 / 6).frame(width: 16)
        Capsule().fill(colorScheme == .dark ? Color(uiColor: UIColor(rnHex: 0xF5F8FF)).opacity(0.06) : perpsGreen.opacity(0.12))
          .frame(width: max(0, width - 16 - filledWidth))
      }
      .frame(height: height)
      .frame(maxHeight: .infinity)
      .scaleEffect(x: (active ? 1.025 : 1) + abs(overshoot) / width,
                   y: (active ? 1.025 : 1) - abs(overshoot) / width * 3)
      .offset(x: overshoot * 0.75)
      .overlay {
        PerpsSliderGesture { state, translation, velocity in
          switch state {
          case .began:
            startValue = value
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(.interpolatingSpring(mass: 1.25, stiffness: 450, damping: 40)) { active = true }
          case .changed:
            guard enabled, let startValue else { return }
            let raw = startValue + Double(translation / width)
            let next = min(1, max(0, raw))
            if value < 0.995 && next >= 0.995 { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
            if value >= 0.005 && next < 0.005 { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            value = next
            let pixel = CGFloat(raw) * width
            let distance = min(80, max(-80, pixel < 0 ? pixel : pixel > width ? pixel - width : 0))
            overshoot = distance / (min(abs(distance) / 80, 1) * 9 + 1)
          case .ended:
            defer { startValue = nil }
            let oldOvershoot = overshoot
            withAnimation(.interpolatingSpring(mass: 1.25, stiffness: 450, damping: 40)) { active = false; overshoot = 0 }
            guard enabled else { UINotificationFeedbackGenerator().notificationOccurred(.error); return }
            var target = value
            var edge = false
            if value >= 0.995 { target = 1; edge = true }
            else if value <= 0.005 { target = 0; edge = true }
            else if abs(velocity) > 100 && !(oldOvershoot != 0 && (value <= 0 || value >= 1)) {
              if velocity > 0 { target = snapPoints.first(where: { $0 > value + 0.005 }) ?? 1 }
              else { target = snapPoints.last(where: { $0 < value - 0.005 }) ?? 0 }
            }
            let spring: Animation = edge
              ? .interpolatingSpring(mass: 0.8, stiffness: 275, damping: 100)
              : .interpolatingSpring(mass: 0.8, stiffness: 800, damping: 42)
            withAnimation(spring, completionCriteria: .logicallyComplete) { value = target } completion: { onSettle?(target) }
          case .cancelled, .failed:
            startValue = nil
            withAnimation(.interpolatingSpring(mass: 1.25, stiffness: 450, damping: 40)) { active = false; overshoot = 0 }
          default: break
          }
        } onTap: { location in
          guard enabled else { UINotificationFeedbackGenerator().notificationOccurred(.error); return }
          let target = min(1, max(0, Double(location / width)))
          withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 800, damping: 42)) { value = target }
          onSettle?(target)
        }.frame(height: 80)
      }
      .accessibilityElement()
      .accessibilityLabel(accessibilityTitle ?? L.t("perps.inputs.amount"))
      .accessibilityValue("\(Int((progress * 100).rounded()))%")
      .accessibilityAdjustableAction { direction in
        guard enabled else { return }
        switch direction {
        case .increment: value = min(1, value + 0.01)
        case .decrement: value = max(0, value - 0.01)
        @unknown default: break
        }
        onSettle?(value)
      }
    }
    .frame(height: 14)
  }
}

private struct PerpsSliderGesture: UIViewRepresentable {
  let action: (UIGestureRecognizer.State, CGFloat, CGFloat) -> Void
  let onTap: (CGFloat) -> Void

  func makeCoordinator() -> Coordinator { Coordinator(action: action, onTap: onTap) }

  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
    pan.delegate = context.coordinator
    view.addGestureRecognizer(pan)
    let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
    tap.delegate = context.coordinator
    view.addGestureRecognizer(tap)
    return view
  }

  func updateUIView(_ view: UIView, context: Context) { context.coordinator.action = action; context.coordinator.onTap = onTap }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    var action: (UIGestureRecognizer.State, CGFloat, CGFloat) -> Void
    var onTap: (CGFloat) -> Void
    init(action: @escaping (UIGestureRecognizer.State, CGFloat, CGFloat) -> Void, onTap: @escaping (CGFloat) -> Void) { self.action = action; self.onTap = onTap }

    @objc func handlePan(_ pan: UIPanGestureRecognizer) {
      action(pan.state, pan.translation(in: pan.view).x, pan.velocity(in: pan.view).x)
    }

    @objc func handleTap(_ tap: UITapGestureRecognizer) {
      if tap.state == .ended { UIImpactFeedbackGenerator(style: .soft).impactOccurred(); onTap(tap.location(in: tap.view).x) }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
  }
}
