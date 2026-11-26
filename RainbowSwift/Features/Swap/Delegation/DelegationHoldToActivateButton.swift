// Port of src/components/hold-to-activate-button/HoldToActivateButton.tsx (the button RevokeDelegationPanel.tsx:339-360 uses),
// with HoldToAuthorizeButtonIcon.tsx, ProgressIcon.tsx:12-93, AnimatedSpinner.tsx and ShimmerAnimation.tsx.
//
// ZStack (capsule, height `height`, overflow hidden, shadow 18px / 12px disabled)   :180-196
// ├── progress ring 31×31, left 15, shown unless disabled                           :197, HoldToAuthorizeButtonIcon.tsx:12-17
// ├── spinner 25, left 18, fades in after 400 ms while processing                   :198-202,:38-39
// ├── label (biometry glyph + label, 20pt heavy)                                    :203-213
// └── shimmer unless disabled                                                       :214
// Gesture: LongPress 500 ms; begin → scale 0.97 + progress 0→100 over 500 ms; start → success haptic, scale 1, then
// onLongPress; finalize → scale 1, progress back over (progress/100)·500 ms.
import LocalAuthentication
import SwiftUI
import UIKit

struct DelegationHoldToActivateButton: View {
  /// `transparent` lets a gradient behind the button show through (RevokeDelegationPanel.tsx:342).
  let backgroundColor: Color
  let disabledBackgroundColor: Color
  var disabled = false
  var disableShimmerAnimation = false
  let isProcessing: Bool
  let label: String
  let processingLabel: String
  let showBiometryIcon: Bool
  var isHardwareWallet = false
  var height: CGFloat = 56
  var textColor: Color = RColor.label
  var progressColor: Color?
  var borderColor: Color?
  var borderWidth: CGFloat = 0
  var accessibilityID: String?
  let onLongPress: () -> Void

  private static let longPressDuration = 0.5
  private static let scaleDuration = 0.15
  // Reanimated withTiming default easing: Easing.inOut(Easing.quad).
  private static let quadInOut = (0.455, 0.03, 0.515, 0.955)

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var progress: CGFloat = 0
  @State private var latched = false
  @State private var scale: CGFloat = 1
  @State private var pressStart: Date?
  @State private var shimmerOffset: CGFloat = -1.5
  @State private var biometrySymbol: String?

  private var enabled: Bool { !disabled && !isProcessing }

  private static func curve(_ duration: Double) -> Animation {
    .timingCurve(quadInOut.0, quadInOut.1, quadInOut.2, quadInOut.3, duration: max(duration, 0.001))
  }

  private var shadow: [ShadowLayer] { disabled ? RShadow.s12 : RShadow.s18 }

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        if !disabled {
          DelegationHoldProgressRing(progress: progress, latched: latched, color: progressColor ?? .white)
            .padding(.leading, 15)
        }
        if isProcessing {
          DelegationSpinner(color: progressColor ?? RColor.labelSecondary, size: 25)
            .padding(.leading, 18)
            .transition(.opacity)
        }
        HStack(spacing: 8) {
          if showBiometryIcon && !isProcessing && !isHardwareWallet, let biometrySymbol {
            Image(systemName: biometrySymbol).font(.system(size: 20, weight: .heavy)).foregroundStyle(textColor)
          }
          RText(isProcessing ? processingLabel : label, .title20, weight: .heavy, color: textColor, numberOfLines: 1, align: .center)
        }
        .frame(maxWidth: .infinity)
        .animation(.interpolatingSpring(mass: 0.8, stiffness: 800, damping: 42), value: isProcessing ? processingLabel : label)
        if !disabled && !disableShimmerAnimation && !AppEnvironment.isTest && !reduceMotion {
          LinearGradient(colors: [Color.white.opacity(0), Color.white.opacity(0.2), Color.white.opacity(0)],
                         startPoint: .trailing, endPoint: .leading)
            .frame(width: geometry.size.width)
            .offset(x: geometry.size.width * shimmerOffset)
            .allowsHitTesting(false)
        }
      }
      .frame(width: geometry.size.width, height: height)
      .background { Capsule().fill(disabled ? disabledBackgroundColor : backgroundColor).rainbowShadow(shadow) }
      .clipShape(Capsule())
      .overlay {
        if let borderColor, borderWidth > 0 { Capsule().strokeBorder(borderColor, lineWidth: borderWidth) }
      }
      .scaleEffect(scale)
      .contentShape(Capsule())
      .onLongPressGesture(minimumDuration: Self.longPressDuration, maximumDistance: 10, pressing: { down in
        guard enabled else { return }
        down ? begin() : finalize()
      }, perform: {
        guard enabled else { return }
        start()
      })
      .accessibilityElement()
      .accessibilityLabel(isProcessing ? processingLabel : label)
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { if enabled { onLongPress() } }
      .accessibilityIdentifier(accessibilityID ?? "")
      .onAppear { startShimmer() }
      .onChange(of: disabled) { _, _ in startShimmer() }
    }
    .frame(height: height)
    .animation(.easeOut(duration: 0.15), value: isProcessing)
    .task { @MainActor in biometrySymbol = Self.biometrySymbol() }
  }

  // MARK: Gesture phases

  private func begin() {
    pressStart = Date()
    latched = false
    withAnimation(Self.curve(Self.scaleDuration)) { scale = 0.97 }
    withAnimation(Self.curve(Self.longPressDuration)) { progress = 1 }
  }

  private func start() {
    UINotificationFeedbackGenerator().notificationOccurred(.success)
    latched = true
    withAnimation(Self.curve(Self.scaleDuration)) { scale = 1 }
    // RN waits for the button to animate back to scale 1 before calling onLongPress.
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.scaleDuration) { onLongPress() }
  }

  private func finalize() {
    let reverse: Double
    if latched {
      reverse = Self.longPressDuration
    } else {
      let t = min(1, max(0, Date().timeIntervalSince(pressStart ?? Date()) / Self.longPressDuration))
      let eased = t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
      reverse = eased * Self.longPressDuration
    }
    pressStart = nil
    withAnimation(Self.curve(Self.scaleDuration)) { scale = 1 }
    withAnimation(Self.curve(reverse)) { progress = 0 }
    // circleFillProgressOverride clears once the shared value is back at 0 (HoldToAuthorizeButtonIcon.tsx:32-37).
    DispatchQueue.main.asyncAfter(deadline: .now() + reverse) { if pressStart == nil { latched = false } }
  }

  // MARK: Shimmer (ShimmerAnimation.tsx:19-23,59-70): -1.5w → 1.5w, 2500 ms, bezier(0.76, 0, 0.24, 1), repeating.

  private func startShimmer() {
    guard !disabled, !disableShimmerAnimation, !AppEnvironment.isTest, !reduceMotion else { return }
    shimmerOffset = -1.5
    withAnimation(.timingCurve(0.76, 0, 0.24, 1, duration: 2.5).repeatForever(autoreverses: false)) { shimmerOffset = 1.5 }
  }

  // MARK: Biometry glyph (BiometricButtonContent.js:23-39): face / touch / passcode; none → no glyph.

  private static func biometrySymbol() -> String? {
    let context = LAContext()
    if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) {
      switch context.biometryType {
      case .faceID: return "faceid"
      case .touchID: return "touchid"
      default: return nil
      }
    }
    return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) ? "lock.circle" : nil
  }
}

// MARK: - HoldToAuthorizeButtonIcon + ProgressIcon

/// Ring 31×31 (container) around a 29pt ProgressIcon drawn in a 33-unit viewBox: radius 14.5, stroke 2 → ×29/33.
/// Opacity interpolates [0, 10, 25] → [0, 0.333, 1], scale [30, 100] → [0.85, 1]; the arc starts at 12 o'clock, clockwise.
private struct DelegationHoldProgressRing: View, Animatable {
  var progress: CGFloat
  let latched: Bool
  let color: Color

  var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  private func interpolate(_ value: CGFloat, _ input: [CGFloat], _ output: [CGFloat]) -> CGFloat {
    guard let first = input.first, let last = input.last else { return value }
    if value <= first { return output[0] }
    if value >= last { return output[output.count - 1] }
    for index in 1..<input.count where value <= input[index] {
      let fraction = (value - input[index - 1]) / (input[index] - input[index - 1])
      return output[index - 1] + (output[index] - output[index - 1]) * fraction
    }
    return output[output.count - 1]
  }

  var body: some View {
    let percent = progress * 100
    let scale = 29.0 / 33.0
    let diameter = 14.5 * 2 * scale
    let stroke = 2 * scale
    ZStack {
      Circle().stroke(Color(hex: 0xD8D8D8).opacity(0.3), style: StrokeStyle(lineWidth: stroke, lineCap: .round))
      Circle().trim(from: 0, to: latched ? 1 : min(1, max(0, progress)))
        .stroke(color, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
        .rotationEffect(.degrees(-90))
    }
    .frame(width: diameter, height: diameter)
    .frame(width: 31, height: 31)
    .opacity(interpolate(percent, [0, 10, 25], [0, 0.333, 1]))
    .scaleEffect(interpolate(percent, [30, 100], [0.85, 1]))
    .accessibilityHidden(true)
  }
}

// MARK: - AnimatedSpinner (components/animations/AnimatedSpinner.tsx:33-103)

/// `chartSpinner.png` (a round-capped 270° arc fading out clockwise) is not in the asset catalog, so the arc is drawn:
/// same geometry, one rotation per 500 ms linear, tinted `color`.
struct DelegationSpinner: View {
  let color: Color
  var size: CGFloat = 28
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var rotation = 0.0
  @State private var visible = false

  var body: some View {
    Circle()
      .trim(from: 0, to: 0.72)
      .stroke(AngularGradient(colors: [color.opacity(0), color], center: .center, startAngle: .degrees(0), endAngle: .degrees(259)),
              style: StrokeStyle(lineWidth: size * 0.12, lineCap: .round))
      .rotationEffect(.degrees(100))
      .padding(size * 0.06)
      .frame(width: size, height: size)
      .rotationEffect(.degrees(rotation))
      .opacity(visible ? 1 : 0)
      .accessibilityHidden(true)
      .task { @MainActor in
        if !reduceMotion {
          withAnimation(.linear(duration: 0.5).repeatForever(autoreverses: false)) { rotation = 360 }
        }
        // SPINNER_ENTER_ANIMATION = FadeIn.delay(400).duration(150) (HoldToActivateButton.tsx:38).
        try? await Task.sleep(for: .milliseconds(400))
        withAnimation(.easeInOut(duration: 0.15)) { visible = true }
      }
  }
}
