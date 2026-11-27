// Port of src/screens/DiscoverScreen.tsx
//
// DiscoverHeader.tsx:23-30,155-193: CMS tabs and 36pt search button.
// DiscoverSectionsPager.tsx:61-66: placeholder only until a surface is available.
// Search mode: 80pt header, 40pt round input + Done.
import SwiftUI

struct DiscoverScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorMode) private var colorMode
  @Environment(AppRouter.self) private var router
  @State private var store = DiscoverStore()
  @State private var surface = DiscoverSurfaceStore()
  @State private var activeTab = "for_you"
  @State private var scrollToTop = 0
  @State private var scrollOffset: CGFloat = 0
  @State private var searching = false
  @State private var query = ""
  @State private var selectedAsset: WalletAsset?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var spinnerRotating = false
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
          DiscoverSections(surface: surface, tab: activeTab, scrollToTop: scrollToTop, scrollOffset: $scrollOffset, onSelect: { token in
            selectedAsset = app.userAssets?.first { $0.chainId == token.chainId && $0.address.lowercased() == token.address.lowercased() }
              ?? token.walletAsset(networks: store.networks)
          }, onTapSearch: {
            searching = true
            searchFocused = true
          })
        }
      }
      // DiscoverScreenContent.tsx:27-28: the sections pager keeps its own testID inside discover-home.
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier(searching ? "" : "discover-sections-pager")
      .overlay(alignment: .top) {
        if !searching {
          LinearGradient(colors: [dark ? .black : .white, .clear], startPoint: .top, endPoint: .bottom)
            .frame(height: 32)
            .opacity(min(max(scrollOffset / 8, 0), 1))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
    }
    // DiscoverScreenContent.tsx:21: discover-home wraps both search and the pager.
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("discover-home")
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
              Button {
                if activeTab == tab.id { scrollToTop += 1 }
                else { activeTab = tab.id; scrollOffset = 0 }
              } label: {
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
        RText("􀊫", RainbowType(size: 16, lineHeight: 21, tracking: 0, weight: .heavy), token: .label)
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
        ZStack {
          RText("􀊫", RainbowType(size: 18, lineHeight: 23, tracking: 0, weight: .semibold), color: RColor.Legacy.blueGreyDark.opacity(0.6))
            .opacity(store.isLoading && !query.isEmpty ? 0 : 1)
            .scaleEffect(reduceMotion || !(store.isLoading && !query.isEmpty) ? 1 : 0.01)
          Image("DiscoverSearchSpinner")
            .renderingMode(.template)
            .resizable()
            .foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.6))
            .frame(width: 20, height: 20)
            .rotationEffect(.degrees(spinnerRotating && !reduceMotion ? 360 : 0))
            .opacity(store.isLoading && !query.isEmpty ? 1 : 0)
            .scaleEffect(reduceMotion || (store.isLoading && !query.isEmpty) ? 1 : 0.01)
        }
        .frame(width: 20, height: 20)
        .animation(.easeInOut(duration: reduceMotion ? 0.2 : 0.3), value: store.isLoading && !query.isEmpty)
        .onAppear {
          withAnimation(.linear(duration: 0.5).repeatForever(autoreverses: false)) {
            spinnerRotating = true
          }
        }
        .onDisappear { spinnerRotating = false }
        TextField("", text: $query, prompt: Text(L.t("discover.search.search_ethereum")).foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.6)))
          .font(.custom(RainbowWeight.semibold.rawValue, size: 18))
          .foregroundStyle(RColor.secondary80)
          .autocorrectionDisabled()
          .textInputAutocapitalization(.never)
          .keyboardType(.asciiCapable)
          .focused($searchFocused)
          .padding(.leading, 4)
          .accessibilityLabel(L.t("discover.search.search_ethereum"))
          .accessibilityIdentifier("discover-search-input")
      }
      .padding(.leading, 12).padding(.trailing, 37)
      .frame(height: 40)
      .background(LinearGradient(colors: RColor.Gradients.searchBar, startPoint: .trailing, endPoint: .leading), in: Capsule())
      .overlay(alignment: .trailing) {
        if !query.isEmpty {
          Button { query = "" } label: {
            RText("􀁡", RainbowType(size: 18, lineHeight: 23, tracking: 0, weight: .bold), color: RColor.Legacy.blueGreyDark.opacity(0.4))
              .offset(y: -0.5)
              .frame(width: 40, height: 40)
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.8))
          .accessibilityLabel("Clear search")
          .accessibilityIdentifier("discover-search-clear-input")
        }
      }
      Button {
        searchFocused = false
        searching = false
        query = ""
      } label: {
        RText(L.t("button.done"), .body17Semibold, color: RColor.Legacy.appleBlue)
      }
      .buttonStyle(.pressAnimation())
      .accessibilityIdentifier("done-button")
    }
    .padding(.horizontal, 20)
    .frame(height: 80)
  }
}
