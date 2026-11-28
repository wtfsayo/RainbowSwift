// Port of src/components/coin-divider/CoinDivider.js
// CoinDivider: 41pt row, padding top 4 / right 19 / bottom 5
// ├── OpenButton: horizontal inset 17, 30pt high, radius 15, blueGreyDark @ 0.06
// │   └── All / Less, 15pt bold, blueGreyDark @ 0.6; caret 8×18, spring 320/24
// └── AssetsValue: 30pt high, 15pt medium, blueGreyDark @ 0.6
// SmallBalancesWrapper: marginTop 13, each coin row 59pt.
import SwiftUI

struct CoinDivider: View {
  let balance: Decimal
  let hasSmallBalances: Bool
  @Binding var isOpen: Bool
  let preferences: CoinListPreferences
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }

  var body: some View {
    HStack {
      if preferences.isEditing {
        HStack(spacing: 8) {
          editButton(preferences.action == .unpin ? L.t("button.unpin") : L.t("button.pin"),
                     active: preferences.action != .none, action: preferences.applyPin)
          editButton(preferences.action == .unhide ? L.t("button.unhide") : L.t("button.hide"),
                     active: preferences.action != .none, action: preferences.applyHidden)
        }
        .padding(.leading, 17)
      } else if hasSmallBalances {
        Button {
          withAnimation(.interpolatingSpring(stiffness: 320, damping: 24)) { isOpen.toggle() }
        } label: {
          HStack(spacing: 6) {
            Text(isOpen ? L.t("button.less") : L.t("button.all"))
              .font(.custom(RainbowWeight.bold.rawValue, size: 15))
              .tracking(0.3)
            Image("CoinDividerArrow")
              .renderingMode(.template)
              .frame(width: 8, height: 18)
              .rotationEffect(.degrees(isOpen ? -90 : 0))
              .offset(x: isOpen ? 5 : 0, y: isOpen ? 1.25 : 0)
          }
          .foregroundStyle(RColor.secondary60)
          .padding(.leading, 10)
          .padding(.trailing, isOpen ? 15 : 10)
          .frame(height: 30)
          .background(RColor.Legacy.blueGreyDark.opacity(0.06), in: RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(.pressAnimation(scaleTo: 0.9))
        .padding(.leading, 17)
        .accessibilityLabel(isOpen ? "Show fewer assets" : "Show all assets")
      }
      Spacer()
      Text(AmountFormatting.nativeDisplay(balance, currency: currency))
        .font(.custom(RainbowWeight.medium.rawValue, size: 15))
        .tracking(0.6)
        .foregroundStyle(RColor.secondary60)
        .padding(.bottom, 1)
        .opacity(hasSmallBalances && !isOpen ? 1 : 0)
        .accessibilityHidden(!hasSmallBalances || isOpen)
        .overlay(alignment: .trailing) {
          if preferences.isEditing || isOpen || !hasSmallBalances {
            // RN positions the Edit/Done button absolutely over the value; it keeps its own intrinsic width.
            editButton(preferences.isEditing ? L.t("button.done") : L.t("button.edit"),
                       active: preferences.isEditing, action: preferences.toggleEditing, alwaysVisible: true)
              .fixedSize()
          }
        }
    }
    .padding(.top, 4)
    .padding(.trailing, 19)
    .padding(.bottom, 5)
    .frame(height: 41)
  }

  private func editButton(_ title: String, active: Bool, action: @escaping () -> Void, alwaysVisible: Bool = false) -> some View {
    Button(action: action) {
      Text(title)
        .font(.custom(RainbowWeight.bold.rawValue, size: 15))
        .tracking(0.3)
        .foregroundStyle(active ? Color.white : RColor.secondary60)
        .opacity(active || alwaysVisible ? 1 : 1.0 / 3.0)
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(active ? RColor.Legacy.appleBlue : RColor.Legacy.blueGreyDark.opacity(0.06), in: Capsule())
    }
    .buttonStyle(.pressAnimation(scaleTo: active || alwaysVisible ? 0.9 : 1))
  }
}
