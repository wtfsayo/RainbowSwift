// Port of src/components/asset-list/RecyclerAssetList2/FastComponents/FastBalanceCoinRow.tsx
import SwiftUI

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
struct BalanceCoinRow: View {
  let name: String
  let symbol: String
  let icon: URL?
  var color: Color?
  var chainBadge: URL?
  /// `item.native.balance.display` (top right)
  let nativeBalanceDisplay: String
  /// `item.balance.display` (bottom left)
  let balanceDisplay: String
  /// `item.native.change` as a percentage number, nil → "-"
  let percentChange: Double?
  var onPress: () -> Void = {}

  var body: some View {
    Button(action: onPress) {
      HStack(alignment: .center, spacing: 0) {
        RainbowCoinIcon(icon: icon, symbol: symbol, color: color, size: 40, chainBadge: chainBadge)
          .padding(.top, 9)
          .frame(height: 59, alignment: .top)

        VStack(alignment: .leading, spacing: 0) {
          HStack(alignment: .top, spacing: 0) {
            RText(name, .deprecated16, weight: .semibold, color: RColor.Legacy.sky, numberOfLines: 1)
              .padding(.trailing, 19)
              .frame(maxWidth: .infinity, alignment: .leading)
            RText(nativeBalanceDisplay, .deprecated16, weight: .bold, color: RColor.Legacy.dark, align: .trailing)
              .fixedSize()
          }
          HStack(alignment: .top, spacing: 0) {
            RText(balanceDisplay, .deprecated14, weight: .bold, color: RColor.Legacy.blueGreyDark50, numberOfLines: 1)
              .padding(.trailing, 19)
              .frame(maxWidth: .infinity, alignment: .leading)
            RText(Self.formatPercentChange(percentChange), .deprecated14, weight: .bold, color: changeColor, align: .trailing)
              .fixedSize()
          }
          .padding(.top, 10)
        }
        .padding(.leading, 10)
        .padding(.bottom, 1)
      }
      .padding(.leading, 9)
      .padding(.trailing, 19)
      .contentShape(Rectangle())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.96))
    .padding(.leading, 10)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("balance-coin-row-\(name)")
  }

  private var changeColor: Color {
    guard let percentChange, percentChange > 0 else { return RColor.Legacy.blueGreyDark50 }
    return RColor.Legacy.green
  }

  /// formatPercentChange → formatPercentageString(toSignificantDigits(min 2 dp, min 0.01)).
  /// No "+" for gains; losses render as "- 1.82%" (the source splits on "-" and rejoins with "- ").
  static func formatPercentChange(_ value: Double?) -> String {
    guard let value else { return "-" }
    let magnitude = abs(value)
    let digits = magnitude != 0 && magnitude < 0.01 ? "0.01" : String(format: "%.2f", magnitude)
    return value < 0 ? "- \(digits)%" : "\(digits)%"
  }
}
