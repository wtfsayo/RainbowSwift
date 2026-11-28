// Port of src/screens/SelectUniqueTokenSheet.tsx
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
