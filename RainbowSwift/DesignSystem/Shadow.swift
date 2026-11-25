import SwiftUI
import UIKit

// Port of design-system shadow presets (src/design-system/layout/shadow.ts).
// iOS applies each layer with shadowRadius = blur / 2 (components/private/ApplyShadow/IOSShadow.tsx),
// so every layer below uses radius = blur / 2.
//
// In dark mode the colored variants ("18px accent", etc.) resolve to the same black layers
// as the plain presets; accent-colored glow only exists in light mode.
struct ShadowLayer {
  let x: CGFloat
  let y: CGFloat
  let blur: CGFloat
  let color: Color
  let opacity: Double
}

enum RShadow {
  private static let far = Color(uiColor: UIColor { traits in
    traits.userInterfaceStyle == .dark
      ? UIColor.black.withAlphaComponent(0.24)
      : UIColor(red: 37 / 255, green: 41 / 255, blue: 46 / 255, alpha: 0.08)
  })
  static let s12: [ShadowLayer] = [
    ShadowLayer(x: 0, y: 4, blur: 12, color: far, opacity: 1),
    ShadowLayer(x: 0, y: 2, blur: 6, color: .black, opacity: 0.02),
  ]
  static let s18: [ShadowLayer] = [
    ShadowLayer(x: 0, y: 6, blur: 18, color: far, opacity: 1),
    ShadowLayer(x: 0, y: 2, blur: 6, color: .black, opacity: 0.02),
  ]
}

extension View {
  /// Applies shadow layers in source order (first layer outermost, as stacked RN views).
  func rainbowShadow(_ layers: [ShadowLayer]) -> some View {
    layers.reduce(AnyView(self)) { view, layer in
      AnyView(view.shadow(color: layer.color.opacity(layer.opacity), radius: layer.blur / 2, x: layer.x, y: layer.y))
    }
  }
}
