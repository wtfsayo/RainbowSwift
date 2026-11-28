// Port of src/features/perps/components/PerpsNavbar.tsx
import SwiftUI

/// HyperliquidLogo.tsx:9-22: box 20, radius 6, border 1 #1B3833 on darkGreen #072723, image 14 tinted mintGreen #98FBE4.
struct PerpsHyperliquidLogo: View {
  var size: CGFloat = 20

  var body: some View {
    RoundedRectangle(cornerRadius: 6).fill(RColor.Perps.logoBackground)
      .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(RColor.Perps.logoBorder, lineWidth: 1))
      .overlay {
        Image("HyperliquidLogo").renderingMode(.template).resizable().scaledToFit()
          .frame(width: size - 6, height: size - 6)
          .foregroundStyle(RColor.Perps.logoMint)
      }
      .frame(width: size, height: size)
  }
}
