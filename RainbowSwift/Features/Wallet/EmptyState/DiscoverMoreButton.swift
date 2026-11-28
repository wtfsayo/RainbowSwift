// Port of src/components/asset-list/RecyclerAssetList2/core/DiscoverMoreButton.tsx
// Sources: src/components/asset-list/RecyclerAssetList2/core/DiscoverMoreButton.tsx,
// src/components/cards/reusables/TintButton.tsx, src/languages/en_US.json (homepage).

import SwiftUI

struct DiscoverMoreButton: View {
  var accent: Color = .blue50
  let onPress: () -> Void

  var body: some View {
    TintButton(title: "\u{1003AC} \(L.t("homepage.discover_web3"))", accent: accent, height: 40, width: 163, onPress: onPress)
  }
}
