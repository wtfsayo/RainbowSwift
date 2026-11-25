import SwiftUI
import UIKit

// Port of <ButtonPressAnimation> (src/components/animations/ButtonPressAnimation/NativeButton.tsx)
// backed by the native iOS Button (ios/Button.swift + ios/Extensions.swift animateTapStart/End):
//   duration 0.16 s, UIViewPropertyAnimator cubic-bezier (0.25, 0.46) (0.45, 0.94),
//   scaleTo default 0.86, hapticType "selection" fired on tap end (useLateHaptic = true).
struct ButtonPressAnimation: ButtonStyle {
  var scaleTo: CGFloat = 0.86
  var duration: Double = 0.16
  var enableHapticFeedback = true

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? scaleTo : 1)
      .animation(.timingCurve(0.25, 0.46, 0.45, 0.94, duration: duration), value: configuration.isPressed)
      .onChange(of: configuration.isPressed) { _, pressed in
        if !pressed && enableHapticFeedback {
          UISelectionFeedbackGenerator().selectionChanged()
        }
      }
  }
}

extension ButtonStyle where Self == ButtonPressAnimation {
  static func pressAnimation(scaleTo: CGFloat = 0.86) -> ButtonPressAnimation {
    ButtonPressAnimation(scaleTo: scaleTo)
  }
}
