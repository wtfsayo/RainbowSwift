// Port of src/screens/DiscoverScreen.tsx
//
// DiscoverHeader.tsx:23-30,155-193: CMS tabs and 36pt search button.
// DiscoverSectionsPager.tsx:61-66: placeholder only until a surface is available.
// Search mode: 80pt header, 40pt round input + Done.
import SwiftUI

@Observable
final class DiscoverSearchIntent {
  var requested = false
}

struct DiscoverScreen: View {
  let searchIntent: DiscoverSearchIntent
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorMode) private var colorMode
  @Environment(AppRouter.self) private var router
  @State private var store = DiscoverStore()
  @State private var surface = DiscoverSurfaceStore()
  @State private var activeTab = "for_you"
  @State private var scrollToTop: [String: Int] = [:]
  @State private var scrollOffsets: [String: CGFloat] = [:]
  @State private var visitedTabs: Set<String> = ["for_you"]
  @State private var transitionStarts: [String: CGFloat] = [:]
  @State private var transitionEnds: [String: CGFloat] = [:]
  @State private var presentedProgress = DiscoverPagerProgress()
  @State private var transitionProgress: CGFloat = 1
  @State private var transitionID = UUID()
  @State private var tabFrames: [String: CGRect] = [:]
  @State private var headerWidth: CGFloat = 0
  @State private var searching = false
  @State private var query = ""
  @State private var selectedAsset: WalletAsset?
  @State private var spinnerRotating = false
  @FocusState private var searchFocused: Bool
  @State private var restoreSearchFocus = false

  var body: some View {
    let dark = colorMode?.isDark ?? (colorScheme == .dark)
    VStack(spacing: 0) {
      if searching { searchHeader } else { header }
      VStack(spacing: 0) {
        GeometryReader { geometry in
        ZStack {
          if surface.tabs.isEmpty {
            DiscoverSections(surface: surface, tab: activeTab, scrollToTop: 0, scrollOffset: .constant(0), onSelect: { _ in }, onTapSearch: {})
          } else {
            ForEach(surface.tabs) { tab in
              if visitedTabs.contains(tab.id) {
                DiscoverSections(surface: surface, tab: tab.id, scrollToTop: scrollToTop[tab.id, default: 0], isActive: !searching && activeTab == tab.id,
                  scrollOffset: Binding(get: { scrollOffsets[tab.id, default: 0] }, set: { value in
                    let clamped = min(max(value, 0), 8)
                    if scrollOffsets[tab.id, default: 0] != clamped { scrollOffsets[tab.id] = clamped }
                  }), onSelect: { token in
                    selectedAsset = app.assetStore.userAssets?.first { $0.chainId == token.chainId && $0.address.lowercased() == token.address.lowercased() }
                      ?? token.walletAsset(networks: store.networks)
                    AssetCandleCache.prefetch(selectedAsset)
                  }, onTapSearch: {
                    searching = true
                    searchFocused = true
                  })
                  .modifier(DiscoverPageOffset(
                    start: transitionStarts[tab.id] ?? restingOffset(tab.id),
                    end: transitionEnds[tab.id] ?? restingOffset(tab.id),
                    progress: transitionProgress, width: geometry.size.width,
                    token: transitionID, presentedProgress: presentedProgress))
                  .opacity(searching ? 0 : 1)
                  .allowsHitTesting(!searching && activeTab == tab.id)
                  .accessibilityHidden(searching || activeTab != tab.id)
              }
            }
          }
          if searching {
            DiscoverSearchResults(store: store, query: query) { token in
              restoreSearchFocus = searchFocused
              searchFocused = false
              selectedAsset = app.assetStore.userAssets?.first { $0.chainId == token.chainId && $0.address.lowercased() == token.address.lowercased() }
                ?? token.walletAsset(networks: store.networks)
              AssetCandleCache.prefetch(selectedAsset)
            }
            .task(id: query) { await store.search(query) }
          }
        }
        .frame(width: geometry.size.width, height: geometry.size.height)
        .clipped()
        }
      }
      // DiscoverScreenContent.tsx:27-28: the sections pager keeps its own testID inside discover-home.
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier(searching ? "" : "discover-sections-pager")
      .overlay(alignment: .top) {
        if !searching {
          LinearGradient(colors: [dark ? .black : .white, .clear], startPoint: .top, endPoint: .bottom)
            .frame(height: 32)
            .opacity(min(max(scrollOffsets[activeTab, default: 0] / 8, 0), 1))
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
    .onChange(of: surface.tabs.map(\.id), initial: true) { _, ids in
      if !ids.contains(activeTab), let first = ids.first {
        activeTab = first
        transitionStarts = [:]
        transitionEnds = [:]
        transitionID = UUID()
        presentedProgress.token = transitionID
        presentedProgress.value = 1
      }
      visitedTabs.insert(activeTab)
    }
    .onChange(of: activeTab) { _, tab in visitedTabs.insert(tab) }
    .onChange(of: router.reselections[.discover]) { _, _ in
      scrollToTop[activeTab, default: 0] += 1
    }
    // DiscoverScreen.tsx:57-64 dismisses the keyboard when the Discover tab loses focus.
    .onChange(of: router.selectedTab) { _, tab in
      if tab != .discover && searching { searchFocused = false }
    }
    .onChange(of: searchIntent.requested, initial: true) { _, requested in
      guard requested else { return }
      searchIntent.requested = false
      searching = true
      searchFocused = true
    }
    .task {
      async let networks: Void = store.loadNetworks()
      async let favorites: Void = store.favoritesStore.loadDefaults()
      async let discover: Void = surface.load()
      _ = await (networks, favorites, discover)
    }
    .expandedAssetSheet(item: $selectedAsset, onDismiss: {
      // DiscoverSearch.tsx:68-79 leaves the search input focused when opening an asset.
      if restoreSearchFocus && searching && router.selectedTab == .discover { searchFocused = true }
      restoreSearchFocus = false
    }) { asset in
      ExpandedAssetSheet(asset: asset) { selectedAsset = nil; router.presentSend(nil) }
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
        ScrollViewReader { proxy in
          ScrollView(.horizontal) {
            HStack(spacing: 16) {
              ForEach(surface.tabs) { tab in
                Button {
                  if activeTab == tab.id { scrollToTop[tab.id, default: 0] += 1 }
                  else {
                    selectTab(tab.id)
                  }
                } label: {
                  RText(tabTitle(tab), .heading22, weight: .heavy,
                    resolvedColor: { [self] mode, contextAccent in activeTab == tab.id ? RForeground.label.resolve(mode: mode, accent: contextAccent) : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
                }
                // DiscoverHeader.tsx:180-185
                .buttonStyle(.pressAnimation(scaleTo: 0.92))
                .background {
                  GeometryReader { geometry in
                    Color.clear.preference(key: DiscoverTabFramesKey.self,
                      value: [tab.id: geometry.frame(in: .named("discover-header"))])
                  }
                }
                .accessibilityIdentifier("discover-section-tab-\(tab.id)")
                .id(tab.id)
              }
            }
            .padding(.leading, 24)
            .padding(.trailing, 80)
            .padding(.top, 40)
            // DiscoverHeader.tsx:232-248: the tab scroll content spans the 80pt header, so descenders stay inside
            // the scroll view's clip bounds.
            .frame(height: 80, alignment: .top)
          }
          .coordinateSpace(name: "discover-header")
          .background {
            GeometryReader { geometry in
              Color.clear.preference(key: DiscoverHeaderWidthKey.self, value: geometry.size.width)
            }
          }
          .scrollIndicators(.hidden)
          .onPreferenceChange(DiscoverTabFramesKey.self) { frames in
            let layoutChanged = frames[activeTab]?.size != tabFrames[activeTab]?.size
            tabFrames = frames
            if layoutChanged { revealTab(activeTab, proxy: proxy, animated: false) }
          }
          .onPreferenceChange(DiscoverHeaderWidthKey.self) { width in
            if width != headerWidth {
              headerWidth = width
              revealTab(activeTab, proxy: proxy, animated: false)
            }
          }
          .onChange(of: activeTab) { _, tab in
            revealTab(tab, proxy: proxy, animated: true)
          }
          .onChange(of: surface.tabs.map(\.id)) { _, _ in
            revealTab(activeTab, proxy: proxy, animated: false)
          }
        }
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

  private func restingOffset(_ id: String) -> CGFloat {
    if id == activeTab { return 0 }
    let index = surface.tabs.firstIndex { $0.id == id } ?? 0
    let activeIndex = surface.tabs.firstIndex { $0.id == activeTab } ?? 0
    return index < activeIndex ? -1 : 1
  }

  private func selectTab(_ id: String) {
    let ids = surface.tabs.map(\.id)
    guard let preferredIndex = ids.firstIndex(of: activeTab),
          let targetIndex = ids.firstIndex(of: id) else { return }
    let progress = presentedProgress.value
    var positions = ids.map { tab -> CGFloat in
      let start = transitionStarts[tab] ?? restingOffset(tab)
      let end = transitionEnds[tab] ?? restingOffset(tab)
      return start + (end - start) * progress
    }
    var sourceIndex = preferredIndex
    for index in ids.indices where abs(positions[index]) < abs(positions[sourceIndex]) {
      sourceIndex = index
    }
    let delta = positions[targetIndex] - positions[sourceIndex]
    let side: CGFloat = abs(positions[targetIndex]) < 1 && delta != 0
      ? (delta < 0 ? -1 : 1) : (targetIndex < sourceIndex ? -1 : 1)
    let targetPosition = abs(positions[targetIndex]) < 1
      ? positions[targetIndex] : positions[sourceIndex] + side
    for index in ids.indices where index != sourceIndex && index != targetIndex {
      if abs(positions[index]) >= 1 || abs(positions[index] - targetPosition) < 0.5 {
        positions[index] = index < targetIndex ? -1 : 1
      }
    }
    positions[targetIndex] = targetPosition
    let starts = Dictionary(uniqueKeysWithValues: zip(ids, positions))
    let ends = Dictionary(uniqueKeysWithValues: ids.indices.map { index in
      let end: CGFloat
      if index == targetIndex {
        end = 0
      } else if abs(positions[index]) < 1 {
        end = positions[index] - targetPosition
      } else {
        end = index < targetIndex ? -1 : 1
      }
      return (ids[index], end)
    })
    let token = UUID()
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction) {
      visitedTabs.insert(id)
      transitionID = token
      presentedProgress.token = token
      presentedProgress.value = 0
      transitionStarts = starts
      transitionEnds = ends
      transitionProgress = 0
      activeTab = id
    }
    DispatchQueue.main.async {
      guard transitionID == token else { return }
      // RN forces ReduceMotion.Never (App.tsx:135): always animate.
      withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 500, damping: 70, initialVelocity: 0)) {
        transitionProgress = 1
      }
    }
  }

  private func revealTab(_ id: String, proxy: ScrollViewProxy, animated: Bool) {
    guard let frame = tabFrames[id], headerWidth > 0, headerWidth > frame.width else { return }
    let anchor: CGFloat
    if frame.minX < 0 {
      anchor = 24 / (headerWidth - frame.width)
    } else if frame.maxX > headerWidth - 67 {
      anchor = 1 - 83 / (headerWidth - frame.width)
    } else {
      return
    }
    if animated {
      withAnimation { proxy.scrollTo(id, anchor: UnitPoint(x: anchor, y: 0.5)) }
    } else {
      proxy.scrollTo(id, anchor: UnitPoint(x: anchor, y: 0.5))
    }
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
            // DiscoverSearchInput.tsx:169-180
            .scaleEffect(!(store.isLoading && !query.isEmpty) ? 1 : 0)
          Image("DiscoverSearchSpinner")
            .renderingMode(.template)
            .resizable()
            .foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.6))
            .frame(width: 20, height: 20)
            .rotationEffect(.degrees(spinnerRotating ? 360 : 0))
            .opacity(store.isLoading && !query.isEmpty ? 1 : 0)
            .scaleEffect(store.isLoading && !query.isEmpty ? 1 : 0)
        }
        .frame(width: 20, height: 20)
        .animation(.easeInOut(duration: 0.3), value: store.isLoading && !query.isEmpty)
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
          // DiscoverSearchInput.tsx:55,63 keeps focus on submit.
          .submitLabel(.search)
          .onSubmit { searchFocused = true }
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

private final class DiscoverPagerProgress {
  var token = UUID()
  var value: CGFloat = 1
}

private struct DiscoverPageOffset: AnimatableModifier {
  let start: CGFloat
  let end: CGFloat
  var progress: CGFloat
  let width: CGFloat
  let token: UUID
  let presentedProgress: DiscoverPagerProgress

  var animatableData: CGFloat {
    get { progress }
    set {
      progress = newValue
      if presentedProgress.token == token { presentedProgress.value = newValue }
    }
  }

  func body(content: Content) -> some View {
    content.offset(x: (start + (end - start) * progress) * width)
  }
}

private struct DiscoverTabFramesKey: PreferenceKey {
  static var defaultValue: [String: CGRect] = [:]
  static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
    value.merge(nextValue(), uniquingKeysWith: { _, next in next })
  }
}

private struct DiscoverHeaderWidthKey: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
