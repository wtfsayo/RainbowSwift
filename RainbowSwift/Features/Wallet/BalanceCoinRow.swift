// Port of src/components/asset-list/RecyclerAssetList2/FastComponents/FastBalanceCoinRow.tsx
// Port of BalanceCoinRow / MemoizedBalanceCoinRow, non-edit mode
// (src/components/asset-list/RecyclerAssetList2/FastComponents/FastBalanceCoinRow.tsx).
//
// rootContainer (row) ─ nonEditMode paddingLeft 10
// └── ButtonPressAnimation scaleTo 0.96
//     └── container (row, alignItems center, paddingLeft 9, marginRight 19)
//         ├── iconContainer (height 59, paddingTop 9) → RainbowCoinIcon size 40
//         └── innerContainer (flex 1, marginLeft 10, marginBottom 1)
//             ├── row (space-between)
//             │   ├── textWrapper (flex 1, paddingRight 19)
//             │   │   └── Text name — 16px/22px semibold, primary (sky), 1 line
//             │   └── LiveTokenText native balance — 16px/22px bold, colors.dark, right
//             └── row bottom (marginTop 10)
//                 ├── textWrapper (flex 1, paddingRight 19)
//                 │   └── Text token amount — 14px/19px bold, blueGreyDark50, 1 line
//                 └── LiveTokenText 24h change — 14px/19px bold, right
//                     positive → colors.green, negative/neutral → blueGreyDark50
//
// Row height = CoinRowHeight 59 (icon 40 + 9 + 10).
import SwiftUI

struct BalanceCoinRow: View {
  let asset: WalletAsset
  var liveQuote: LiveTokenStore.Quote?
  var isEditing = false
  var isHidden = false
  var isPinned = false
  var isSelected = false
  var onPress: () -> Void = {}

  var body: some View {
    HStack(spacing: 0) {
      if isEditing {
        Button(action: onPress) {
          ZStack {
            if isSelected {
              Circle().fill(RColor.Legacy.appleBlue)
              Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
            } else if isHidden || isPinned {
              Circle().fill(RColor.Legacy.blueGreyDark50)
              Image(systemName: isPinned ? "pin.fill" : "eye.slash.fill")
                .font(.system(size: isPinned ? 11 : 10, weight: .bold)).foregroundStyle(.white)
            } else {
              Circle().stroke(RColor.Legacy.blueGreyDark.opacity(0.12), lineWidth: 1.5)
            }
          }
          .frame(width: 22, height: 22)
          .frame(width: 51, height: 40, alignment: .leading)
          .padding(.leading, 19)
          .frame(width: 47, alignment: .leading)
        }
        .buttonStyle(.pressAnimation())
        .accessibilityLabel(isSelected ? "Deselect \(asset.name)" : "Select \(asset.name)")
      }
      Button(action: onPress) {
      HStack(alignment: .center, spacing: 0) {
        RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: assetColor, size: 40,
                        chainBadge: asset.chainId == 1 ? nil : asset.chainBadgeURL)
          .padding(.top, 9)
          .frame(height: 59, alignment: .top)

        VStack(alignment: .leading, spacing: 0) {
          HStack(alignment: .top, spacing: 0) {
            RText(asset.name, .deprecated16, weight: .semibold, token: .primary, numberOfLines: 1)
              .padding(.trailing, 19)
              .frame(maxWidth: .infinity, alignment: .leading)
            RText(liveBalanceDisplay, .deprecated16, weight: .bold, color: RColor.Legacy.dark, align: .trailing)
              .fixedSize()
              .accessibilityIdentifier("balance-coin-row-value-\(asset.name)")
          }
          HStack(alignment: .top, spacing: 0) {
            RText(asset.balanceDisplay, .deprecated14, weight: .bold, color: RColor.Legacy.blueGreyDark50, numberOfLines: 1)
              .padding(.trailing, 19)
              .frame(maxWidth: .infinity, alignment: .leading)
            RText(AmountFormatting.percentChange(liveQuote?.dayChange ?? asset.relativeChange24h), .deprecated14, weight: .bold, color: changeColor, align: .trailing)
              .fixedSize()
          }
          .padding(.top, 10)
        }
        .opacity(isHidden ? 0.4 : 1)
        .padding(.leading, 10)
        .padding(.bottom, 1)
      }
      .padding(.leading, 9)
      .padding(.trailing, 19)
      .contentShape(Rectangle())
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.96))
    }
    .padding(.leading, isEditing ? 0 : 10)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("balance-coin-row-\(asset.name)")
  }

  private var liveBalanceDisplay: String {
    guard let quote = liveQuote, let value = quote.walletValue(amount: asset.amount) else { return asset.nativeDisplay }
    let uncapped = Decimal(string: quote.price).map { asset.amount * $0 }
    return (uncapped.map { $0 > value } == true ? "~" : "") + AmountFormatting.nativeDisplay(value)
  }

  private var assetColor: Color? {
    guard let value = asset.primaryColor else { return nil }
    let hex = value.hasPrefix("#") ? String(value.dropFirst()) : value
    guard hex.count == 6, let number = UInt32(hex, radix: 16) else { return nil }
    return Color(hex: number)
  }

  private var changeColor: Color {
    guard let change = liveQuote?.dayChange ?? asset.relativeChange24h, change > 0 else { return RColor.Legacy.blueGreyDark50 }
    return RColor.Legacy.green
  }
}
