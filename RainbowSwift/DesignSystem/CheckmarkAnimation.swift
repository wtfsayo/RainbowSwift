// Port of src/components/animations/CheckmarkAnimation.tsx
import SwiftUI

struct CheckmarkAnimation: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var circleScale: CGFloat = 0.4
  @State private var circleOpacity = 0.0
  @State private var checkScale: CGFloat = 0.5
  @State private var checkRotation = 22.0
  @State private var checkOpacity = 0.0
  @State private var circlePulse: CGFloat = 1
  @State private var checkPulse: CGFloat = 1
  @State private var rippleOpacity = 0.0
  @State private var rippleScale: CGFloat = 0.6

  private let green = Color.checkmarkGreen
  private let timing = Animation.timingCurve(0.455, 0.03, 0.515, 0.955, duration: 0.25)

  var body: some View {
    ZStack {
      Circle()
        .fill(gradient(opacity: 0.03))
        .frame(width: 120, height: 120)
        .scaleEffect(reduceMotion ? 0.6 : rippleScale)
        .opacity(reduceMotion ? 0 : rippleOpacity)

      Circle()
        .fill(gradient(opacity: 0.06))
        .frame(width: 100, height: 100)
        .scaleEffect((reduceMotion ? 1 : circleScale) * (reduceMotion ? 1 : circlePulse))
        .opacity(reduceMotion ? 1 : circleOpacity)

      checkmark
        .fill(green)
        .frame(width: 120, height: 120)
        .scaleEffect((reduceMotion ? 1 : checkScale) * (reduceMotion ? 1 : checkPulse))
        .rotationEffect(.degrees(reduceMotion ? 0 : checkRotation))
        .opacity(reduceMotion ? 1 : checkOpacity)
    }
    .frame(width: 120, height: 120)
    .clipShape(Circle())
    .scaleEffect(reduceMotion ? 1 : circleScale)
    .opacity(reduceMotion ? 1 : circleOpacity)
    .frame(maxWidth: .infinity)
    .frame(height: 132)
    .accessibilityHidden(true)
    // CheckmarkAnimation.tsx:21-83 enters the circle and check with independent springs.
    .onAppear {
      withAnimation(timing) { circleOpacity = 1 }
      withAnimation(.interpolatingSpring(mass: 1, stiffness: 260, damping: 12)) { circleScale = 1 }
      withAnimation(.timingCurve(0.455, 0.03, 0.515, 0.955, duration: 0.2).delay(0.2)) { checkOpacity = 1 }
      withAnimation(.interpolatingSpring(mass: 1, stiffness: 280, damping: 10).delay(0.25)) { checkRotation = 0 }
      withAnimation(.interpolatingSpring(mass: 1, stiffness: 280, damping: 12).delay(0.25)) { checkScale = 1 }
    }
    // CheckmarkAnimation.tsx:85-95 uses delayed 250 ms timing sequences for each pulse.
    .task(id: reduceMotion) {
      guard !reduceMotion else { return }
      do {
        try await Task.sleep(for: .seconds(4.05))
        while !Task.isCancelled {
          withAnimation(timing) { circlePulse = 1.05; rippleOpacity = 1; rippleScale = 1 }
          try await Task.sleep(for: .seconds(0.25))
          withAnimation(timing) { circlePulse = 1; rippleOpacity = 0; rippleScale = 0.6 }
          try await Task.sleep(for: .seconds(2.5))
        }
      } catch { return }
    }
    .task(id: reduceMotion) {
      guard !reduceMotion else { return }
      do {
        try await Task.sleep(for: .seconds(4.25))
        while !Task.isCancelled {
          withAnimation(timing) { checkPulse = 1.1 }
          try await Task.sleep(for: .seconds(0.25))
          withAnimation(timing) { checkPulse = 1 }
          try await Task.sleep(for: .seconds(2.5))
        }
      } catch { return }
    }
  }

  private func gradient(opacity: Double) -> RadialGradient {
    RadialGradient(stops: [.init(color: green.opacity(opacity), location: 0.5), .init(color: .clear, location: 1)], center: .center, startRadius: 0, endRadius: 60)
  }

  // LargeCheckmarkIcon.tsx:6-11, in its original 120-point coordinate space.
  private var checkmark: Path {
    Path { path in
      path.move(to: CGPoint(x: 55.0928, y: 82.834))
      path.addCurve(to: CGPoint(x: 59.6826, y: 80.5391), control1: CGPoint(x: 57.0947, y: 82.834), control2: CGPoint(x: 58.6328, y: 82.1016))
      path.addLine(to: CGPoint(x: 82.2412, y: 46.5547))
      path.addCurve(to: CGPoint(x: 83.3154, y: 43.3076), control1: CGPoint(x: 82.998, y: 45.4316), control2: CGPoint(x: 83.3154, y: 44.333))
      path.addCurve(to: CGPoint(x: 78.2861, y: 38.4736), control1: CGPoint(x: 83.3154, y: 40.5488), control2: CGPoint(x: 81.1426, y: 38.4736))
      path.addCurve(to: CGPoint(x: 73.916, y: 41.0371), control1: CGPoint(x: 76.3574, y: 38.4736), control2: CGPoint(x: 75.1123, y: 39.1816))
      path.addLine(to: CGPoint(x: 54.9951, y: 70.7246))
      path.addLine(to: CGPoint(x: 45.498, y: 59.3721))
      path.addCurve(to: CGPoint(x: 41.6406, y: 57.5898), control1: CGPoint(x: 44.4727, y: 58.1514), control2: CGPoint(x: 43.2764, y: 57.5898))
      path.addCurve(to: CGPoint(x: 36.6602, y: 62.4727), control1: CGPoint(x: 38.7598, y: 57.5898), control2: CGPoint(x: 36.6602, y: 59.665))
      path.addCurve(to: CGPoint(x: 38.1006, y: 66.0127), control1: CGPoint(x: 36.6602, y: 63.7422), control2: CGPoint(x: 37.0264, y: 64.792))
      path.addLine(to: CGPoint(x: 50.6738, y: 80.832))
      path.addCurve(to: CGPoint(x: 55.0928, y: 82.834), control1: CGPoint(x: 51.8701, y: 82.2236), control2: CGPoint(x: 53.2861, y: 82.834))
      path.closeSubpath()
    }
  }
}
