import SwiftUI
import UIKit

// Port of <ButtonPressAnimation> (src/components/animations/ButtonPressAnimation/NativeButton.tsx)
// backed by the native iOS Button (ios/Button.swift + ios/Extensions.swift animateTapStart/End):
//   duration 0.16 s, UIViewPropertyAnimator cubic-bezier (0.25, 0.46) (0.45, 0.94),
//   scaleTo default 0.86, hapticType "selection" fired on tap end (useLateHaptic = true).
enum ButtonHaptic {
  case selection, light, medium, heavy, soft, rigid, success, warning, error

  func fire() {
    switch self {
    case .selection: UISelectionFeedbackGenerator().selectionChanged()
    case .light: UIImpactFeedbackGenerator(style: .light).impactOccurred()
    case .medium: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    case .heavy: UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    case .soft: UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    case .rigid: UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
    case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
    case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
  }
}

struct ButtonPressAnimation: ButtonStyle {
  var scaleTo: CGFloat = 0.86
  var enableHapticFeedback = true
  var hapticType: ButtonHaptic = .selection
  var useLateHaptic = true

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? scaleTo : 1)
      .animation(.timingCurve(0.25, 0.46, 0.45, 0.94, duration: 0.16), value: configuration.isPressed)
      // A gesture attached inside a ButtonStyle label swallows the Button's action, so the late haptic keys off release.
      .onChange(of: configuration.isPressed) { _, pressed in
        guard enableHapticFeedback, pressed != useLateHaptic else { return }
        hapticType.fire()
      }
  }
}

extension ButtonStyle where Self == ButtonPressAnimation {
  static func pressAnimation(scaleTo: CGFloat = 0.86, enableHapticFeedback: Bool = true,
                             hapticType: ButtonHaptic = .selection, useLateHaptic: Bool = true) -> ButtonPressAnimation {
    ButtonPressAnimation(scaleTo: scaleTo, enableHapticFeedback: enableHapticFeedback,
                         hapticType: hapticType, useLateHaptic: useLateHaptic)
  }
}
