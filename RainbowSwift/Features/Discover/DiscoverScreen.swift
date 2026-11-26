// Port of src/screens/DiscoverScreen.tsx
//
// DiscoverHeader.tsx:23-30,155-193: CMS tabs and 36pt search button.
// DiscoverSectionsPager.tsx:61-66: placeholder only until a surface is available.
// Search mode: 80pt header, 40pt round input + Done, debounce 350ms.
import SwiftUI

struct DiscoverScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorMode) private var colorMode
  @Environment(AppRouter.self) private var router
  @State private var store = DiscoverStore()
  @State private var surface = DiscoverSurfaceStore()
  @State private var activeTab = "for_you"
  @State private var searching = false
  @State private var query = ""
  @State private var selectedAsset: WalletAsset?
  @State private var showingNetworks = false
  @FocusState private var searchFocused: Bool

  var body: some View {
    let dark = colorMode?.isDark ?? (colorScheme == .dark)
    VStack(spacing: 0) {
      if searching { searchHeader } else { header }
      VStack(spacing: 0) {
        if searching {
          DiscoverSearchResults(store: store, query: query) { token in
            searchFocused = false
            selectedAsset = app.userAssets?.first { $0.chainId == token.chainId && $0.address.lowercased() == token.address.lowercased() }
              ?? token.walletAsset(networks: store.networks)
          }
          .task(id: query) { await store.search(query) }
        } else {
          DiscoverSections(surface: surface, tab: activeTab) { token in
            selectedAsset = app.userAssets?.first { $0.chainId == token.chainId && $0.address.lowercased() == token.address.lowercased() }
              ?? token.walletAsset(networks: store.networks)
          }
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("discover-sections-pager")
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("discover-home")
    }
    .rainbowColorMode(dark ? .dark : .light)
    .background((dark ? Color.black : Color.white).ignoresSafeArea())
    .task {
      async let networks: Void = store.loadNetworks()
      async let favorites: Void = store.favoritesStore.loadDefaults()
      async let discover: Void = surface.load()
      _ = await (networks, favorites, discover)
    }
    .expandedAssetSheet(item: $selectedAsset) { asset in
      ExpandedAssetSheet(asset: asset) { selectedAsset = nil; router.present(.send) }
    }
    .sheet(isPresented: $showingNetworks) {
      NetworkSelector(selected: $store.selectedChain) { _ in showingNetworks = false }
    }
  }

  private var header: some View {
    ZStack(alignment: .topTrailing) {
      if surface.tabs.isEmpty {
        HStack(spacing: 16) {
          ForEach([72, 84, 92, 76], id: \.self) { width in
            BlockSkeleton(borderRadius: 12)
              .frame(width: CGFloat(width), height: 26)
          }
        }
        .padding(.leading, 24)
        .padding(.top, 40)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
      } else {
        ScrollView(.horizontal) {
          HStack(spacing: 16) {
            ForEach(surface.tabs) { tab in
              Button { activeTab = tab.id } label: {
                RText(tabTitle(tab), .heading22, weight: .heavy,
                  resolvedColor: { [self] mode, contextAccent in activeTab == tab.id ? RForeground.label.resolve(mode: mode, accent: contextAccent) : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("discover-section-tab-\(tab.id)")
            }
          }
          .padding(.leading, 24)
          .padding(.trailing, 80)
          .padding(.top, 40)
        }
        .scrollIndicators(.hidden)
      }
      if !surface.tabs.isEmpty {
        HStack(spacing: 0) {
          LinearGradient(colors: [.clear, colorScheme == .dark ? .black : RColor.surfacePrimary],
                         startPoint: .leading, endPoint: .trailing)
            .frame(width: 119)
          (colorScheme == .dark ? Color.black : RColor.surfacePrimary).frame(width: 19)
        }
        .allowsHitTesting(false)
      }

      Button {
        searching = true
        searchFocused = true
      } label: {
        Image(systemName: "magnifyingglass")
          .font(.system(size: 16, weight: .heavy))
          .rainbowForeground(.label)
          .frame(width: 36, height: 36)
          .rainbowBackground(.surfaceSecondaryElevated, in: Circle())
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.8))
      .accessibilityLabel("Search")
      .accessibilityIdentifier("discover-search-icon")
      .padding(.trailing, 19)
      .padding(.top, 28)
    }
    .frame(height: 80)
    .overlay(alignment: .bottom) { RColor.separator.frame(height: 1) }
  }

  private func tabTitle(_ tab: DiscoverSurfaceNode) -> String {
    let translated = L.t("discover.sections.\(tab.id)")
    return translated.hasPrefix("[missing ") ? tab.label : translated
  }

  private var searchHeader: some View {
    HStack(spacing: 16) {
      HStack(spacing: 4) {
        Image(systemName: "magnifyingglass")
          .foregroundStyle(RColor.secondary60)
        TextField(L.t("discover.search.search_ethereum"), text: $query)
          .font(.custom(RainbowWeight.semibold.rawValue, size: 17))
          .foregroundStyle(RColor.secondary80)
          .autocorrectionDisabled()
          .textInputAutocapitalization(.never)
          .keyboardType(.asciiCapable)
          .focused($searchFocused)
          .accessibilityIdentifier("discover-search")
        if !query.isEmpty {
          Button { query = "" } label: {
            Image(systemName: "xmark.circle.fill").foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.4))
          }
          .accessibilityLabel("Clear search")
        }
      }
      .padding(.horizontal, 12)
      .frame(height: 40)
      .background(LinearGradient(colors: RColor.Gradients.searchBar, startPoint: .trailing, endPoint: .leading), in: Capsule())
      Button { showingNetworks = true } label: {
        Image(systemName: "line.3.horizontal.decrease.circle")
          .font(.system(size: 20, weight: .semibold))
          .foregroundStyle(store.selectedChain == nil ? RColor.labelSecondary : RColor.Legacy.appleBlue)
      }
      .accessibilityLabel("Filter networks")
      Button {
        searchFocused = false
        searching = false
        query = ""
      } label: {
        RText(L.t("button.done"), .body17Semibold, color: RColor.Legacy.appleBlue)
      }
      .buttonStyle(.pressAnimation())
    }
    .padding(.horizontal, 20)
    .frame(height: 80)
  }
}
