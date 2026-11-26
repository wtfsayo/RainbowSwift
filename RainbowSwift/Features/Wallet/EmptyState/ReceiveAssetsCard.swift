// Port of src/components/cards/ReceiveAssetsCard.tsx
import SwiftUI

// Port of <ReceiveAssetsCard> (src/components/cards/ReceiveAssetsCard.tsx), RECEIVE_CARD_HEIGHT 174.
//
// GenericCard type stretch (padding 20, radius 24, surfacePrimaryElevated, shadow 18px)
// └── Stack space 36
//     ├── Inline alignHorizontal justify
//     │   ├── Stack space 16
//     │   │   ├── Text 22pt heavy label — "Receive assets"
//     │   │   └── Box maxWidth 210 → Text 15pt semibold labelSecondary, 2 lines —
//     │   │       "You can also long press your\naddress above to copy it."
//     │   └── ButtonPressAnimation scaleTo 0.8 → IconOrb accent, icon U+100582, shadow accent
//     └── TintButton height 36 — "U+100405 Copy Address" (copy + success haptic + toast)
struct ReceiveAssetsCard: View {
  let accent: Color
  let onPressQRCode: () -> Void
  let onPressCopy: () -> Void
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    GenericCard(type: .stretch) {
      VStack(alignment: .leading, spacing: 36) {
        HStack(alignment: .top) {
          VStack(alignment: .leading, spacing: 16) {
            RText(L.t("cards.receive.receive_assets"), .heading22, weight: .heavy, token: .label)
            RText(L.t("cards.receive.description"), .sub15, weight: .semibold,
                  token: .labelSecondary, numberOfLines: 2)
              .frame(maxWidth: 210, alignment: .leading)
          }
          Spacer(minLength: 0)
          Button(action: onPressQRCode) {
            IconOrb(color: accent, icon: "\u{100582}", hasShadow: true)
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.8))
          .accessibilityLabel(L.t("button.my_qr_code"))
        }
        TintButton(title: "\u{100405} \(L.t("cards.receive.copy_address"))", accent: accent, height: 36, style: colorScheme == .dark ? .translucent : .tint, onPress: onPressCopy)
          .accessibilityIdentifier("copy-address-button")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("receive-card")
  }
}
