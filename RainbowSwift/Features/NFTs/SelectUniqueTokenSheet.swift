// Port of src/screens/SelectUniqueTokenSheet.tsx
// iOS body background, top inset 34; centered sheet handle with vertical padding 10.
// RecyclerAssetList2 type select-nft: family headers and NFT cards only, no pull-to-refresh;
// selecting a card calls onSelect with the unique asset and dismisses the sheet.
import SwiftUI

struct SelectUniqueTokenSheet: View {
  let onSelect: (UniqueToken) -> Void
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var store = NFTStore()

  var body: some View {
    VStack(spacing: 0) {
      Capsule()
        .fill(RColor.labelTertiary)
        .frame(width: 36, height: 5)
        .padding(.vertical, 10)
        .accessibilityHidden(true)
      if let address = app.account?.address {
        ScrollView {
          NFTFamilies(store: store, address: address) { token in
            onSelect(token)
            dismiss()
          }
        }
        .scrollIndicators(.visible)
      }
    }
    .rainbowBackgroundMode(.body)
    .padding(.top, 34)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RColor.surfacePrimary.ignoresSafeArea())
    .task(id: app.account?.address) {
      if let address = app.account?.address { await store.load(address: address) }
    }
  }
}
