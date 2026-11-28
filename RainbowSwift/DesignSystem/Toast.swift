import SwiftUI

// Port of <Toast> (src/components/toasts/Toast.tsx) inside <ToastPositionContainer>
// (src/components/toasts/ToastPositionContainer.js), as mounted by WalletScreen.
//
// ToastPositionContainer: absolute, left/right 0, height 40, bottom = bottom(0) - 40, pointerEvents none
// └── Animated.View — spring {damping 14, mass 1, stiffness 121.6}, opacity = progress,
//     translateY = interpolate(progress, [0, 1], [distance 90, targetTranslate 0])
//     └── Container: RowWithMargins margin 5, self center, alignItems/justify center
//         padding 9 / 10 / 11 / 10, borderRadius 20, backgroundColor colors.darkModeDark #404656
//         bottom = (insets.bottom || 40) + 60, maxWidth deviceWidth - 38, zIndex 100
//         shadow.buildAsObject(0, 6, 10, colors.shadow #000, 0.14) — raw RN shadowRadius 10
//         └── TruncatedText 1 line tail — size smedium (14), weight bold, color whiteLabel #FFF,
//             legacy Text: letterSpacing 'rounded' 0.6, no lineHeight (natural line box, untrimmed)
struct Toast: View {
  let text: String
  let isVisible: Bool
  var distance: CGFloat = 90
  var targetTranslate: CGFloat = 0

  var body: some View {
    GeometryReader { geo in
      let bottomInset = geo.safeAreaInsets.bottom
      Text(text)
        .font(.custom(RainbowWeight.bold.rawValue, size: 14))
        .tracking(0.6)
        .foregroundColor(.white)
        .lineLimit(1)
        .truncationMode(.tail)
        .padding(.top, 9)
        .padding(.horizontal, 10)
        .padding(.bottom, 11)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RColor.toastBackground))
        .shadow(color: .black.opacity(0.14), radius: 10, x: 0, y: 6)
        .frame(maxWidth: geo.size.width - 38)
        .opacity(isVisible ? 1 : 0)
        .offset(y: isVisible ? targetTranslate : distance)
        .animation(.interpolatingSpring(mass: 1, stiffness: 121.6, damping: 14), value: isVisible)
        .frame(maxWidth: .infinity)
        .position(x: geo.size.width / 2, y: geo.size.height - ((bottomInset == 0 ? 40 : bottomInset) + 60) - 20)
        .allowsHitTesting(false)
    }
    .ignoresSafeArea()
  }
}
