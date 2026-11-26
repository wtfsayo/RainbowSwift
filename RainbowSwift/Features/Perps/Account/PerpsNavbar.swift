// Port of src/features/perps/components/PerpsNavbar.tsx (+ HyperliquidLogo.tsx, Navbar.tsx)
// Navbar: height 60, horizontal inset 20 (Navbar.tsx:25-26,64-78)
// ├─ left: account avatar 36 (ImageAvatar.js:19-26 "header")
// ├─ title: HyperliquidLogo 20 + title 20pt heavy, gap 10 (PerpsNavbar.tsx:53-58)
// └─ right: history button (account route only) padding 4 / circle 40, fillTertiary,
//    separatorSecondary border 4/3, glyph U+10042B 17pt heavy (PerpsNavbar.tsx:30-46)
// The pushed routes (search / new position) keep their own system titles, so the
// per-route title switch of getPerpsTitle (PerpsNavbar.tsx:66-77) is native navigation here.
import SwiftUI

private let navbarHeight: CGFloat = 60
private let navbarHorizontalInset: CGFloat = 20
/// styles/constants.ts:1 THICK_BORDER_WIDTH
private let thickBorderWidth: CGFloat = 4.0 / 3.0

struct PerpsNavbar: View {
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.dismiss) private var dismiss
  /// Navigation.handleAction(Routes.PERPS_TRADE_HISTORY_SCREEN) (PerpsNavbar.tsx:79-81)
  let onPressHistory: () -> Void

  var body: some View {
    ZStack {
      HStack {
        avatar
        Spacer()
        historyButton
      }.padding(.horizontal, navbarHorizontalInset)
      HStack(spacing: 10) {
        PerpsHyperliquidLogo()
        RText(L.t("perps.common.title"), RainbowType(size: 20, lineHeight: 24, tracking: 0.36, weight: .heavy), weight: .heavy, token: .label, align: .center)
      }
    }
    .frame(maxWidth: .infinity)
    .frame(height: navbarHeight)
    .padding(.top, 8)
    .overlay(alignment: .top) { sheetHandle }
  }

  /// SheetHandle.tsx:19-35 (36×5, radius 3, HANDLE_COLOR rgba(245,248,255,.3) dark / LIGHT_HANDLE_COLOR rgba(59,66,83,.3) light),
  /// bottom-aligned in the 8pt strip above the navbar. AppRouter presents perps full screen (no native drag-down),
  /// so dragging the handle down dismisses it like the RN sheet.
  private var sheetHandle: some View {
    Capsule()
      .fill(colorScheme == .dark ? Color(hex: 0xF5F8FF).opacity(0.3) : Color(hex: 0x3B4253).opacity(0.3))
      .frame(width: 36, height: 5)
      .frame(width: 120, height: 32, alignment: .top)
      .contentShape(Rectangle())
      .offset(y: 3)
      .gesture(DragGesture(minimumDistance: 12).onEnded { value in
        if value.translation.height > 40 { dismiss() }
      })
      .accessibilityElement()
      .accessibilityLabel(L.t("perps.common.close"))
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { dismiss() }
  }

  /// AccountImage → ImageAvatar / ContactAvatar "header" (36). RN opens Routes.CHANGE_WALLET_SHEET on press;
  /// AppRouter.Sheet.changeWallet shares one slot with the presenting perps route, so the avatar is display-only here.
  private var avatar: some View {
    let accent = app.account?.accentColor ?? RColor.label
    return ZStack {
      if let url = app.account?.avatarURL {
        AsyncImage(url: url) { image in
          image.resizable().scaledToFill()
        } placeholder: {
          RColor.Legacy.skeleton
        }
        .clipShape(Circle())
      } else {
        Circle().fill(accent)
        // ContactAvatar textSize 'large' (ImageAvatar.js:21)
        Text((app.account?.emoji ?? "").uppercased()).font(.system(size: 20))
      }
    }
    .frame(width: 36, height: 36)
    .rainbowShadow([
      ShadowLayer(x: 0, y: 4, blur: 12, color: colorScheme == .dark ? .black : accent, opacity: colorScheme == .dark ? 0.16 : 0.2),
      ShadowLayer(x: 0, y: 2, blur: 6, color: .black, opacity: 0.02),
    ])
    .padding(.trailing, 10)
  }

  private var historyButton: some View {
    Button(action: onPressHistory) {
      ZStack {
        Color.clear.rainbowBackground(.fillTertiary, in: Circle())
        Circle().strokeBorder(RColor.separatorSecondary, lineWidth: thickBorderWidth)
        RText("\u{10042B}", RainbowType(size: 17, lineHeight: 22, tracking: 0, weight: .heavy), weight: .heavy, token: .label, align: .center)
      }
      .frame(width: 40, height: 40)
      .padding(4)
    }
    .buttonStyle(.pressAnimation())
    .accessibilityLabel(L.t("perps.activity.title"))
    .accessibilityIdentifier("perps-history-button")
  }
}

/// HyperliquidLogo.tsx:9-22: box 20, radius 6, border 1 #1B3833 on darkGreen #072723, image 14 tinted mintGreen #98FBE4.
struct PerpsHyperliquidLogo: View {
  var size: CGFloat = 20

  var body: some View {
    RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x072723))
      .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: 0x1B3833), lineWidth: 1))
      .overlay {
        Image("HyperliquidLogo").renderingMode(.template).resizable().scaledToFit()
          .frame(width: size - 6, height: size - 6)
          .foregroundStyle(Color(hex: 0x98FBE4))
      }
      .frame(width: size, height: size)
  }
}
