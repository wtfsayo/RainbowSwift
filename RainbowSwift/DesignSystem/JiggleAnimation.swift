// Port of src/components/animations/JiggleAnimation.tsx
import SwiftUI

private struct JiggleAnimation: ViewModifier {
  let enabled: Bool
  var amplitude: Double = 2
  var duration: Double = 0.125

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var rotation = 0.0
  @State private var durationFactor = Double.random(in: 0.95...1.05)
  @State private var initialFactor = Double.random(in: 0.5...1)
  @State private var direction = Bool.random() ? 1.0 : -1.0

  func body(content: Content) -> some View {
    content
      .rotationEffect(.degrees(rotation))
      .task(id: enabled && !reduceMotion) {
        let instanceDuration = duration * durationFactor
        // JiggleAnimation.tsx:21-56 uses Reanimated's default in-out quadratic easing.
        if enabled && !reduceMotion {
          withAnimation(.timingCurve(0.455, 0.03, 0.515, 0.955, duration: instanceDuration / 2)) {
            rotation = amplitude * initialFactor * direction
          }
          do {
            try await Task.sleep(for: .seconds(instanceDuration / 2))
          } catch {
            return
          }
          guard !Task.isCancelled else { return }
          withAnimation(.timingCurve(0.455, 0.03, 0.515, 0.955, duration: instanceDuration).repeatForever(autoreverses: true)) {
            rotation = -amplitude * direction
          }
        } else if reduceMotion {
          var transaction = Transaction()
          transaction.disablesAnimations = true
          withTransaction(transaction) { rotation = 0 }
        } else {
          withAnimation(.timingCurve(0.455, 0.03, 0.515, 0.955, duration: instanceDuration / 2)) {
            rotation = 0
          }
        }
      }
  }
}

extension View {
  func jiggle(enabled: Bool, amplitude: Double = 2, duration: Double = 0.125) -> some View {
    modifier(JiggleAnimation(enabled: enabled, amplitude: amplitude, duration: duration))
  }
}
