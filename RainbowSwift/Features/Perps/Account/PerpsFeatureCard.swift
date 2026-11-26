// Port of src/components/asset-list/RecyclerAssetList2/cards/PerpsFeatureCard.tsx
// Card: height 92, padding 16, radius 28, dark accent fill 16%, gradient border
// 8-16%; orb 60/radius 30, row gap 16; text NEW 12, title 20, subtitle 15;
// dismiss button 24 at top/right 16; press scales 0.96 and 0.8.
import SwiftUI

struct PerpsFeatureCard: View {
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorMode) private var colorMode
  @AppStorage("dismissed-perps-feature-card") private var dismissed = false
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
              Circle().fill(LinearGradient(colors: [.clear, accent.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
              Circle().strokeBorder(accent.opacity(0.06), lineWidth: 2)
              Image(systemName: "infinity").font(.system(size: 28, weight: .heavy)).foregroundStyle(accent)
            }.frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 10) {
              RText(L.t("new").uppercased(), RainbowType(size: 12, lineHeight: 16, tracking: 0.54, weight: .black), color: accent)
              VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                  RText(title ?? L.t("perps.feature_card.title"), .title20, weight: .heavy)
                  Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .heavy)).foregroundStyle(RColor.label.opacity(0.3))
                }
                RText(subtitle ?? L.t("perps.feature_card.subtitle"), .sub15, weight: .bold, token: .labelTertiary, numberOfLines: 1)
              }
            }
            Spacer(minLength: 0)
          }.environment(\.colorMode, colorScheme == .dark ? colorMode : .light)
            .padding(.horizontal, 16).frame(maxWidth: .infinity, alignment: .leading).frame(height: 92)
            .background(accent.opacity(brightenDarkModeBackground ? 0.20 : 0.16), in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(LinearGradient(colors: [accent.opacity(0.16), accent.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 2))
        }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        if isDismissable {
          Button { dismissed = true } label: {
            Image(systemName: "xmark").font(.system(size: 12, weight: .black)).foregroundStyle(RColor.labelQuaternary).frame(width: 24, height: 24).background(accent.opacity(0.08), in: Circle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.8)).padding(16)
        }
      }.rainbowAccentColor(accent).sheet(isPresented: $showingPerps) { PerpsNavigator() }
    }
  }
}
