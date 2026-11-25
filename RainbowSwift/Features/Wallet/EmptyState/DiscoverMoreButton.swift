// Port of src/components/asset-list/RecyclerAssetList2/core/DiscoverMoreButton.tsx
// Sources: src/components/asset-list/RecyclerAssetList2/core/DiscoverMoreButton.tsx,
// src/components/cards/reusables/TintButton.tsx, src/languages/en_US.json (homepage).
// TintButton 163×40, radius 99, dark background accent at 10%; press scale 0.92.
// └── centered text "􀎬 Discover Web3", 15pt bold, account accent color.
// The remote discover_enabled flag gates the action, not the button appearance.

import SwiftUI

struct DiscoverMoreButton: View {
  var accent: Color = .blue50
  let discoverEnabled: Bool
  let onPress: () -> Void

  var body: some View {
    TintButton(title: "\u{1003AC} \(L.t("homepage.discover_web3"))", accent: accent, height: 40, width: 163) {
      if discoverEnabled { onPress() }
    }
  }
}
