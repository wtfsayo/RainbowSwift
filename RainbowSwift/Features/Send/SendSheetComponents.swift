// Port of src/features/transfer/components/SendAssetFormToken.js
// SendAssetFormToken: centered form minHeight 167; asset amount + max, spacer 15,
// native currency amount + max; footer contains send button and gas speed.
// SendCoinRow: icon 40, name and balance; ButtonPressAnimation.
// SendConfirmationSheet: 24px content inset, 50px icon, 19px to-row margins,
// recipient, divider, HoldToAuthorizeButton with 19px horizontal inset.
import SwiftUI

struct SendAssetRow: View {
  let asset: WalletAsset
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 10) {
        RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: nil, size: 40, chainBadge: asset.chainBadgeURL)
        VStack(alignment: .leading, spacing: 5) {
          RText(asset.name, .deprecated16, weight: .semibold, color: RColor.label)
          RText(asset.balanceDisplay, .deprecated14, weight: .bold, color: RColor.secondary60)
        }
        Spacer()
        RText(asset.nativeDisplay, .deprecated16, weight: .bold, color: RColor.label)
      }
      .frame(minHeight: 59)
      .contentShape(Rectangle())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.96))
  }
}

struct SendConfirmation: View {
  let asset: WalletAsset
  let amount: String
  let recipient: String
  let fee: String
  let sending: Bool
  let send: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      RText("Sending", .heading22, weight: .heavy, color: RColor.label)
        .frame(maxWidth: .infinity).padding(.top, 17)
      HStack {
        VStack(alignment: .leading, spacing: 12) {
          RText("\(amount) \(asset.symbol)", .heading26, weight: .heavy, color: RColor.label)
          RText(asset.name, .deprecated16, weight: .heavy, color: .blue50)
        }
        Spacer()
        RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: nil, size: 50, chainBadge: asset.chainBadgeURL)
      }.padding(.top, 24)
      RText("to", .deprecated16, weight: .heavy, color: RColor.secondary60).padding(.vertical, 19)
      RText(recipient, .heading26, weight: .heavy, color: RColor.label, numberOfLines: 1)
      RText("Network fee: \(fee) ETH", .deprecated14, weight: .bold, color: RColor.secondary60).padding(.top, 12)
      Rectangle().fill(RColor.separator).frame(height: 1).padding(.vertical, 30)
      Text(sending ? "Sending…" : "Hold to Send")
        .font(.custom(RainbowWeight.heavy.rawValue, size: 20))
        .foregroundStyle(RColor.label)
        .frame(maxWidth: .infinity).frame(height: 60)
        .background(Color.blue50, in: RoundedRectangle(cornerRadius: 20))
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 1, perform: { if !sending { send() } })
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if !sending { send() } }
      Spacer(minLength: 24)
    }
    .padding(.horizontal, 24)
    .background(RColor.surfacePrimary)
  }
}
