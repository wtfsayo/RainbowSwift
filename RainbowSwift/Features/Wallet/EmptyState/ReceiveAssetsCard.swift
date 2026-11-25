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

  var body: some View {
    GenericCard(type: .stretch) {
      VStack(alignment: .leading, spacing: 36) {
        HStack(alignment: .top) {
          VStack(alignment: .leading, spacing: 16) {
            RText("Receive assets", .heading22, weight: .heavy, color: RColor.label)
            RText("You can also long press your\naddress above to copy it.", .sub15, weight: .semibold,
                  color: RColor.labelSecondary, numberOfLines: 2)
              .frame(maxWidth: 210, alignment: .leading)
          }
          Spacer(minLength: 0)
          Button(action: onPressQRCode) {
            IconOrb(color: accent, icon: "\u{100582}", hasShadow: true)
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.8))
          .accessibilityLabel("My QR Code")
        }
        TintButton(title: "\u{100405} Copy Address", accent: accent, height: 36, onPress: onPressCopy)
          .accessibilityIdentifier("copy-address-button")
      }
    }
  }
}
