// Port of src/screens/NoNeedWCSheet.tsx
import SwiftUI

struct NoNeedWCSheet: View {
  @Environment(\.dismiss) private var dismiss
  @State private var contentHeight: CGFloat = 1

  var body: some View {
    VStack(spacing: 0) {
      Text("😮").font(.system(size: 40)).padding(.top, 12)
      Text(L.t("dapp_browser.no_wc_needed.title"))
        .font(.custom(RainbowWeight.bold.rawValue, size: 22))
        .foregroundStyle(RColor.label)
        .padding(.top, 9)
      Text(L.t("dapp_browser.no_wc_needed.description"))
        .font(.custom(RainbowWeight.medium.rawValue, size: 17))
        .foregroundStyle(RColor.secondary60)
        .multilineTextAlignment(.center)
        .padding(.top, 16)
        .padding(.bottom, 23)
      Button { dismiss() } label: {
        Text(L.t("dapp_browser.no_wc_needed.cta"))
          .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
          .foregroundStyle(.white)
          .frame(maxWidth: .infinity).frame(height: 52)
          .background(RColor.Legacy.appleBlue, in: Capsule())
      }
      .buttonStyle(.pressAnimation())
    }
    .padding(.horizontal, 24)
    .padding(.bottom, 12)
    .fixedSize(horizontal: false, vertical: true)
    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RColor.surfacePrimaryElevated)
    .accessibilityIdentifier("wc-redirect-sheet")
    .presentationDetents([.height(max(1, contentHeight))])
    .presentationDragIndicator(.hidden)
  }
}
