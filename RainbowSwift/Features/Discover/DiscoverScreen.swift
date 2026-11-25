// Port of src/screens/DiscoverScreen.tsx
//
// Box black, full height
// ├── safe-area top + 80pt header, 1pt separator
// │   ├── unavailable surface: tabs skeletons 72/84/92/76 x 26, gap 16
// │   └── search button 36 x 36, right 19, top 28, press scale 0.8
// └── sections fallback (20pt top, 32pt gap) or search results
// Search mode: 80pt header, 40pt round input + Done, debounce 350ms.
import SwiftUI

struct DiscoverScreen: View {
  @Environment(AppModel.self) private var app
  @State private var store = DiscoverStore()
  @State private var searching = false
  @State private var query = ""
  @FocusState private var searchFocused: Bool

  var body: some View {
    VStack(spacing: 0) {
      if searching {
        searchHeader
        DiscoverSearchResults(store: store, query: query)
          .task(id: query) { await store.search(query) }
      } else {
        header
        DiscoverSections()
      }
    }
    .background(Color.black.ignoresSafeArea())
  }

  private var header: some View {
    ZStack(alignment: .topTrailing) {
      HStack(spacing: 16) {
        ForEach([72, 84, 92, 76], id: \.self) { width in
          Skeleton { RoundedRectangle(cornerRadius: 12) }
            .frame(width: CGFloat(width), height: 26)
        }
      }
      .padding(.leading, 24)
      .padding(.top, 40)
      .frame(maxWidth: .infinity, alignment: .leading)
      .clipped()

      Button {
        searching = true
        searchFocused = true
      } label: {
        Image(systemName: "magnifyingglass")
          .font(.system(size: 16, weight: .heavy))
          .foregroundStyle(RColor.label)
          .frame(width: 36, height: 36)
          .background(RColor.surfaceSecondaryElevated, in: Circle())
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.8))
      .accessibilityLabel("Search")
      .padding(.trailing, 19)
      .padding(.top, 28)
    }
    .frame(height: 80)
    .overlay(alignment: .bottom) { RColor.separator.frame(height: 1) }
  }

  private var searchHeader: some View {
    HStack(spacing: 16) {
      HStack(spacing: 4) {
        Image(systemName: "magnifyingglass")
          .foregroundStyle(RColor.Legacy.blueGreyDark50)
        TextField("Search all of Ethereum", text: $query)
          .font(.custom(RainbowWeight.semibold.rawValue, size: 17))
          .foregroundStyle(RColor.Legacy.dark)
          .autocorrectionDisabled()
          .textInputAutocapitalization(.never)
          .keyboardType(.asciiCapable)
          .focused($searchFocused)
        if !query.isEmpty {
          Button { query = "" } label: {
            Image(systemName: "xmark.circle.fill").foregroundStyle(RColor.Legacy.blueGreyDark50)
          }
          .accessibilityLabel("Clear search")
        }
      }
      .padding(.horizontal, 12)
      .frame(height: 40)
      .background(Color.white.opacity(0.12), in: Capsule())
      Button {
        searchFocused = false
        searching = false
        query = ""
      } label: {
        RText("Done", .body17Semibold, color: RColor.Legacy.appleBlue)
      }
      .buttonStyle(.pressAnimation())
    }
    .padding(.horizontal, 20)
    .frame(height: 80)
  }
}
