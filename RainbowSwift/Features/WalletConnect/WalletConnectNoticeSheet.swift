// Port of src/screens/WalletConnectRedirectSheet.tsx
import SwiftUI

struct WalletConnectNoticeSheet: View {
  let notice: WalletConnectService.Notice
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var scenePhase
  @State private var contentHeight: CGFloat = 1

  private var titleKey: String {
    switch notice {
    case .connect: "connect"
    case .sign: "sign"
    case .signCanceled: "sign_canceled"
    case .transaction: "transaction_sent"
    case .transactionCanceled: "transaction_canceled"
    case .error: ""
    }
  }

  var body: some View {
    Group {
      if case .error(let key) = notice {
        VStack(spacing: 0) {
          Text(L.t("walletconnect.errors.generic_title"))
            .font(.custom(RainbowWeight.heavy.rawValue, size: 26))
            .foregroundStyle(RColor.label).multilineTextAlignment(.center)
            .padding(.bottom, 36)
          ScrollView {
            Text(L.t("walletconnect.errors.\(key)"))
              .font(.custom(RainbowWeight.medium.rawValue, size: 17))
              .foregroundStyle(RColor.secondary60).multilineTextAlignment(.center)
          }
          .frame(maxHeight: key == "request_unsupported_methods" ? 37 : 57)
          .padding(.bottom, 20)
          Button { dismiss() } label: {
            Text(L.t("walletconnect.errors.go_back"))
              .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
              .foregroundStyle(RColor.Legacy.appleBlue)
              .frame(maxWidth: .infinity).frame(height: 52)
              .background(RColor.Legacy.appleBlue.opacity(0.04), in: RoundedRectangle(cornerRadius: 18))
          }.buttonStyle(.pressAnimation())
        }
        .padding(.horizontal, 32).padding(.vertical, 44)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(key == "request_unsupported_methods" ? 250 : 270)])
      } else {
        VStack(spacing: 0) {
          Text(notice.id == WalletConnectService.Notice.signCanceled.id || notice.id == WalletConnectService.Notice.transactionCanceled.id ? "👻" : "🥳")
            .font(.system(size: 32)).padding(.top, 12)
          Text(L.t("walletconnect.titles.\(titleKey)"))
            .font(.custom(RainbowWeight.bold.rawValue, size: 23))
            .foregroundStyle(RColor.Legacy.dark).padding(.top, 9)
          Text(L.t("walletconnect.go_back_to_your_browser"))
            .font(.custom(RainbowWeight.regular.rawValue, size: 23))
            .tracking(0.6)
            .lineSpacing(max(0, 28 - (FontMetrics.ascent + FontMetrics.descent) / FontMetrics.unitsPerEm * 23))
            .foregroundStyle(RColor.secondary60).multilineTextAlignment(.center)
            .padding(.top, 4).padding(.bottom, 23)
        }
        .padding(.horizontal, 24)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityIdentifier("wc-redirect-sheet")
        .presentationDetents([.height(max(1, contentHeight))])
        .onChange(of: scenePhase) { _, phase in if phase == .background { dismiss() } }
      }
    }
    .background(RColor.surfacePrimaryElevated)
    .presentationDragIndicator(.hidden)
  }
}
