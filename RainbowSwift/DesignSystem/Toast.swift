import SwiftUI

// Port of <Toast> (src/components/toasts/Toast.tsx) inside <ToastPositionContainer>
// (src/components/toasts/ToastPositionContainer.js), as mounted by WalletScreen.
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
