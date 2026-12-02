// Port of src/components/asset-list/RecyclerAssetList2/cards/PerpsFeatureCard.tsx
import SwiftUI

struct PerpsFeatureCard: View {
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorMode) private var colorMode
  @AppStorage(.dismissedPerpsFeatureCard) private var dismissed: Bool
  @State private var showingPerps = false
  var brightenDarkModeBackground = false
  var isDismissable = true
  var title: String? = nil
  var subtitle: String? = nil

  private var accent: Color { app.account?.accentColor ?? RColor.label }

  var body: some View {
    if !dismissed || !isDismissable {
      ZStack(alignment: .topTrailing) {
        Button { showingPerps = true } label: {
          HStack(spacing: 16) {
            ZStack {
              Circle().fill(accent.opacity(0.08))
              // src/components/asset-list/RecyclerAssetList2/cards/PerpsFeatureCard.tsx:90-92.
              Circle().fill(LinearGradient(colors: [.clear, accent.reinterpretedAsSRGB().opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
              Circle().strokeBorder(accent.opacity(0.06), lineWidth: 2)
              Image("infinity").renderingMode(.template).foregroundStyle(accent)
            }.frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 10) {
              RText(L.t("new").uppercased(), RainbowType(size: 12, lineHeight: 16, tracking: 0.54, weight: .black), color: accent)
              VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                  RText(title ?? L.t("perps.feature_card.title"), .title20, weight: .heavy)
                  RText("\u{100BFB}", .caption13, weight: .heavy, color: RColor.label.opacity(0.3))
                }
                RText(subtitle ?? L.t("perps.feature_card.subtitle"), .sub15, weight: .bold, token: .labelTertiary, numberOfLines: 1)
              }
            }
            Spacer(minLength: 0)
          }.environment(\.colorMode, colorScheme == .dark ? colorMode : .light)
            .padding(.horizontal, 16).frame(maxWidth: .infinity, alignment: .leading).frame(height: 92)
            .background(accent.opacity(brightenDarkModeBackground ? 0.20 : 0.16), in: RoundedRectangle(cornerRadius: 28))
            // src/components/asset-list/RecyclerAssetList2/cards/PerpsFeatureCard.tsx:58-59.
            .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(LinearGradient(colors: [accent.reinterpretedAsSRGB().opacity(0.16), accent.reinterpretedAsSRGB().opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 2))
        }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        if isDismissable {
          Button { dismissed = true } label: {
            RText("\u{100184}", RainbowType(size: 12, lineHeight: 12, tracking: 0, weight: .black), weight: .black, token: .labelQuaternary).frame(width: 24, height: 24).background(accent.opacity(0.08), in: Circle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.8)).padding(16)
        }
      }.rainbowAccentColor(accent).panModalSheet(isPresented: $showingPerps, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, background: perpsBackground, showsHandle: false, interactWithScrollView: true, transitionDuration: 0.3, springDamping: 1, avoidsKeyboard: false) { PerpsNavigator(destination: nil) }
    }
  }
}
