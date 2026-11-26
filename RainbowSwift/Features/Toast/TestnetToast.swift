// Port of src/components/toasts/TestnetToast.tsx
// TestnetToast → Toast: centered bottom pill, network-colored dot and network name.
import SwiftUI

struct TestnetToast: View {
  @AppStorage("connectedToAnvil") private var connectedToAnvil = false
  let chainId: Int

  var body: some View {
    if chainId == 1 && connectedToAnvil {
      HStack(spacing: 5) {
        Circle().fill(RColor.labelSecondary).frame(width: 6, height: 6)
        RText("Anvil", .sub15Semibold, color: .white)
      }
      .padding(.horizontal, 15).padding(.vertical, 10)
      .background(RColor.surfacePrimary, in: Capsule())
      .accessibilityIdentifier("testnet-toast-Anvil")
      .allowsHitTesting(false)
    }
  }
}
