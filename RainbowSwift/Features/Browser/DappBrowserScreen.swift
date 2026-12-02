// Port of src/features/dapp-browser/screens/DappBrowser.tsx
// Dimensions.ts:7–17,50; BrowserTab.tsx:269–294; ProgressBar.tsx:18–54.
// Search.tsx:50–71,148–167; SearchInput.tsx:308–331,411–480; SearchResults.tsx:167–249.
// SearchInput.tsx:207-215,323-328,465-476; SearchResults.tsx:182-192,233-236; TabButton.tsx:88-127.
import SwiftUI

private struct BrowserScrollOffsetKey: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}


struct DappBrowserScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @Environment(AppRouter.self) private var router
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  private var browserBackground: Color { colorScheme == .dark ? .black : RColor.shellBrowserSurface }
  @State private var store = BrowserStore.shared
  @State private var address = ""
  @State private var showingTabs = false
  @State private var tabViewProgress: CGFloat = 0
  @State private var switchState = BrowserTabSwitchState()
  @State private var switchGestureID = UUID()
  @State private var browserSize = CGSize.zero
  @State private var tabScrollOffset: CGFloat = 0
  @State private var recenterGeneration = 0
  @State private var snapshotTransitionID: UUID?
  @State private var showingControlPanel = false
  @State private var tabDragOffsets: [UUID: CGFloat] = [:]
  @State private var tabGestureScales: [UUID: CGFloat] = [:]
  @State private var closingTabs: Set<UUID> = []
  @State private var draggingTab: UUID?
  @FocusState private var addressFocused: Bool
  @State private var measuredKeyboardHeight: CGFloat?

  // utils/keyboardHeight.ts:3–31 supplies the height before the keyboard reports its frame.
  private var keyboardHeight: CGFloat {
    if let measuredKeyboardHeight { return measuredKeyboardHeight }
    let height = UIScreen.main.bounds.height
    switch height {
    case 568, 667: return 216
    case 736: return 226
    case 812, 844, 852, 874: return 291
    case 896: return 301
    case 956: return 318
    default: return floor(height / 3)
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      ZStack {
        animatedTabs
        if addressFocused {
          searchResults.transition(.opacity)
        }
      }
      // Search.tsx:122-145 searchViewProgress uses snappierSpringConfig.
      .animation(.interpolatingSpring(mass: 0.8, stiffness: 800, damping: 42), value: addressFocused)
      .accessibilityIdentifier("browser-screen")
      toolbar
        // Search.tsx:45-48 fades the browser bar over the first 75% of tab-view progress.
        .modifier(BrowserBarOpacity(progress: tabViewProgress))
        .overlay(alignment: .bottom) {
          if !addressFocused, !store.active.isHome {
            GeometryReader { geo in
              Capsule().fill(app.accentColor)
                // ProgressBar.tsx:18-28 switches between slowestFadeConfig and snappierSpringConfig.
                .opacity(showingTabs || store.active.progress == 0 || store.active.progress == 1 ? 0 : 1)
                .animation(.interpolatingSpring(mass: 0.8, stiffness: 800, damping: 42), value: showingTabs)
                .animation(store.active.progress == 0 || store.active.progress == 1
                  ? .timingCurve(0.22, 1, 0.36, 1, duration: 0.5)
                  : .interpolatingSpring(mass: 0.8, stiffness: 800, damping: 42), value: store.active.progress)
                .frame(width: geo.size.width * store.active.progress)
                .frame(maxWidth: .infinity)
            }.frame(height: 2).allowsHitTesting(false)
          }
        }
        .offset(y: store.active.toolbarCollapsed && !addressFocused && !showingTabs && !store.active.isHome ? 62 : 0)
        .frame(height: store.active.toolbarCollapsed && !addressFocused && !showingTabs && !store.active.isHome ? 26 : 88, alignment: .bottom)
        .clipped()
        .overlay {
          if store.active.toolbarCollapsed && !store.active.isHome && !addressFocused && !showingTabs {
            Color.clear.contentShape(Rectangle()).onTapGesture {
              withAnimation(.spring(response: 0.35, dampingFraction: 1)) {
                store.active.toolbarCollapsed = false
              }
            }
          }
        }
        .contentShape(Rectangle())
        .padding(.bottom, addressFocused ? max(0, keyboardHeight - TabBarMetrics.height) : 0)
        .allowsHitTesting(!showingTabs)
        .accessibilityHidden(showingTabs)
        .overlay(alignment: .top) { tabViewToolbar }
    }
    .background {
      browserBackground
        .overlay {
          RColor.browserTabViewBackground
            .modifier(TabViewBackgroundOpacity(progress: tabViewProgress))
        }
        .ignoresSafeArea()
    }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { notification in
      guard addressFocused, let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
            frame.height > 0 else { return }
      measuredKeyboardHeight = frame.height
    }
    .onAppear {
      store.restoreTabs()
      syncAddress()
      openRequestedURL()
    }
    .task {
      // screenshots.ts:98-109 defers pruning until after startup.
      do { try await Task.sleep(for: .seconds(10)) } catch { return }
      store.pruneScreenshots()
    }
    .onChange(of: store.requestedURL) { _, _ in openRequestedURL() }
    .task {
      async let trending: Void = store.fetchTrending()
      async let apps: Void = store.fetchSearchableApps()
      _ = await (trending, apps)
    }
    .task(id: "\(app.account?.address ?? "")-\(remoteConfig.bool("featured_results"))") {
      if let address = app.account?.address { await store.fetchFeatured(address: address) }
    }
    .onChange(of: store.activeID) { _, _ in
      store.active.toolbarCollapsed = false
      syncAddress()
    }
    .onChange(of: store.active.url) { _, _ in if !addressFocused { syncAddress() } }
    .onChange(of: store.savedSession) { _, _ in
      store.saveSession()
    }
    .onChange(of: scenePhase) { _, phase in
      if phase != .active { store.captureScreenshot(store.active) }
    }
    .onChange(of: addressFocused) { _, focused in
      if focused {
        store.active.toolbarCollapsed = false
        if !store.active.isHome, let url = store.active.url { address = url.absoluteString }
        DispatchQueue.main.async { UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil) }
      } else { syncAddress() }
    }
    // navigation/config.tsx:197-205 dims by 0.7; DappControlPanel draws that backdrop itself.
    .panModalSheet(isPresented: $showingControlPanel, topOffset: 0, cornerRadius: 0, backdropOpacity: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      DappControlPanel(origin: store.active.isHome ? nil : store.active.url)
    }
    .sheet(item: Binding(get: { store.requestQueue.current }, set: { _ in })) { request in
      DappRequestPresenter(request: request, queue: store.requestQueue)
        .id(request.id)
        .interactiveDismissDisabled()
    }
  }

  private var toolbar: some View {
    HStack(spacing: 12) {
      if let account = app.account {
        Color.clear.frame(width: addressFocused ? 0 : 44, height: 44)
          .overlay(alignment: .leading) {
            Button { showingControlPanel = true } label: {
              ZStack {
                if let url = account.avatarURL {
                  AccountAvatarImage(url: url) { browserBackground }
                } else {
                  Circle().fill(account.accentColor)
                  Text(account.emoji).font(.system(size: 22))
                }
              }
              .frame(width: 44, height: 44)
              .clipShape(Circle())
            }
            .accessibilityLabel("Account and site controls")
            .accessibilityIdentifier("account-icon")
            .buttonStyle(.pressAnimation(scaleTo: 0.8))
            .opacity(addressFocused ? 0 : 1)
            .allowsHitTesting(!addressFocused)
            .accessibilityHidden(addressFocused)
          }
          .padding(.trailing, addressFocused ? -12 : 0)
      }
      HStack(spacing: 0) {
        if !addressFocused, !store.active.isHome { siteMenu }
        TextField("", text: $address, prompt: addressFocused ? Text(L.t("dapp_browser.address_bar.input_placeholder")).foregroundColor(RColor.labelQuaternary) : nil)
          .font(.custom((addressFocused ? RainbowWeight.semibold : .bold).rawValue, size: addressFocused ? 20 : 17))
          .foregroundColor(!addressFocused && !store.active.isHome ? .clear : RColor.label)
          .tracking(addressFocused ? 0.36 : 0)
          .multilineTextAlignment(addressFocused ? .leading : .center)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .keyboardType(.webSearch)
          .submitLabel(.go)
          .focused($addressFocused)
          .onSubmit {
            guard !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            store.open(store.search(address).first?.url ?? address)
            addressFocused = false
          }
          .padding(.leading, addressFocused || store.active.isHome ? 16 : 0)
          .padding(.trailing, store.active.isHome && !addressFocused ? 16 : 0)
          .frame(maxWidth: .infinity)
          .overlay {
            if !addressFocused && store.active.isHome && address.isEmpty {
              RText(L.t("dapp_browser.address_bar.input_placeholder"), .body17, weight: .bold, token: .labelQuaternary, align: .center)
                .allowsHitTesting(false)
            }
          }
          .accessibilityLabel(L.t("dapp_browser.address_bar.input_placeholder"))
          .accessibilityIdentifier("browser-search-input")
        if addressFocused && !address.isEmpty {
          Button { address = "" } label: {
            Image(systemName: "xmark.circle.fill").foregroundStyle(RColor.labelQuaternary)
              .frame(width: 44, height: 44)
          }.accessibilityLabel("Clear text")
        } else if !addressFocused, !store.active.isHome {
          Button {
            if store.active.isLoading { store.active.webView.stopLoading() } else { store.active.webView.reload() }
          } label: {
            RText(store.active.isLoading ? "􀆄" : "􀅈", RainbowType(size: store.active.isLoading ? 16 : 17, lineHeight: 20, tracking: 0, weight: .heavy), token: .label, align: .center)
              .frame(width: 40, height: 48)
          }
          .accessibilityLabel(store.active.isLoading ? "Stop" : "Reload")
        }
      }
      .frame(height: 48)
      .foregroundStyle(RColor.label)
      // SearchInput.tsx:412-430,530-560: the URL is centred across the whole bar with 40pt insets, clipped
      // (not ellipsised) under a right fade mask (FadeMask fadeEdgeInset 36, fadeWidth 12).
      .overlay {
        if !addressFocused && !store.active.isHome {
          GeometryReader { bar in
            ViewThatFits(in: .horizontal) {
              RText(address, .body17, weight: .bold, token: .label, numberOfLines: 1, align: .center)
                .fixedSize()
                .frame(maxWidth: .infinity)
              RText(address, .body17, weight: .bold, token: .label, numberOfLines: 1)
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 40)
            .frame(width: bar.size.width, height: bar.size.height)
            .clipped()
            .mask {
              LinearGradient(stops: [
                .init(color: RColor.shellBlack, location: 0),
                .init(color: RColor.shellBlack, location: max(0, (bar.size.width - 48) / max(1, bar.size.width))),
                .init(color: RColor.shellBlack.opacity(0), location: max(0, (bar.size.width - 36) / max(1, bar.size.width))),
              ], startPoint: .leading, endPoint: .trailing)
            }
          }
          .allowsHitTesting(false)
        }
      }
      .modifier(BrowserButtonChrome(shape: RoundedRectangle(cornerRadius: 18, style: .continuous), lightShadows: false))
      Button {
        if addressFocused { addressFocused = false }
        else { setTabViewVisible(true) }
      } label: {
        RText(addressFocused ? "􀆈" : "􀐅", RainbowType(size: 17, lineHeight: 20, tracking: 0, weight: .heavy),
              weight: .heavy, token: addressFocused ? .labelSecondary : .label, align: .center)
          .frame(width: 44, height: 44)
          .modifier(BrowserButtonChrome(shape: Circle(), lightShadows: false, hideDarkModeShadows: true))
      }
      .accessibilityLabel(addressFocused ? L.t("button.done") : "Tabs")
      .contextMenu {
        if !addressFocused {
          if store.tabs.count > 1 {
            Button(store.tabs.count == 2 ? L.t("dapp_browser.menus.close_both_tabs") : L.t("dapp_browser.menus.close_all_tabs", ["numberOfClosableTabs": String(store.tabs.count)]), systemImage: "xmark", role: .destructive) {
              for tab in store.tabs { store.closeTab(tab.id) }
            }
          }
          if !store.active.isHome || store.tabs.count > 1 {
            Button(L.t("dapp_browser.menus.close_this_tab"), systemImage: "xmark", role: .destructive) { store.closeTab(store.active.id) }
          }
          Button(L.t("dapp_browser.menus.new_tab"), systemImage: "plus.square.on.square") { store.newTab() }
        }
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.86))
    }
    // Search.tsx:50-57 animates bar padding and account opacity with slowSpring.
    .animation(.interpolatingSpring(mass: 3, stiffness: 800, damping: 500), value: addressFocused)
    .padding(.horizontal, 16)
    .frame(height: 88)
    .background(browserBackground)
    .simultaneousGesture(tabSwitchGesture)
  }

  private var siteMenu: some View {
    Menu {
      Button(L.t("dapp_browser.menus.close_tab"), systemImage: "xmark", role: .destructive) { store.closeTab(store.active.id) }
      if let url = store.active.url {
        ShareLink(item: url) { Label(L.t("dapp_browser.menus.share"), systemImage: "square.and.arrow.up") }
        if !BrowserSearch.isSearch(url) {
          let site = BrowserIdentity.favorite(for: url, favicon: store.active.favicon)
          let isFavorite = store.isFavorite(site.url)
          Button(L.t(isFavorite ? "dapp_browser.menus.undo_favorite" : "dapp_browser.menus.favorite"), systemImage: isFavorite ? "star.slash" : "star") {
            store.toggleFavorite(site)
          }
        }
      }
      Button(L.t("dapp_browser.menus.home"), systemImage: "house") {
        store.active.webView.stopLoading()
        store.active.isHome = true
        address = ""
      }
      if store.active.canGoForward {
        Button(L.t("dapp_browser.menus.forward"), systemImage: "arrowshape.forward") { store.active.webView.goForward() }
      }
      if store.active.canGoBack {
        Button(L.t("dapp_browser.menus.back"), systemImage: "arrowshape.backward") { store.active.webView.goBack() }
      }
    } label: {
      RText("􀍡", RainbowType(size: 17, lineHeight: 20, tracking: 0, weight: .heavy), token: .label, align: .center).frame(width: 40, height: 48)
    }.accessibilityLabel("Site menu")
  }


  private func iconButton(_ label: String, image: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      RText(image, RainbowType(size: 20, lineHeight: 24, tracking: 0, weight: .heavy), token: .label, align: .center)
        .foregroundStyle(RColor.label.opacity(disabled ? 0.3 : 0.8))
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
    .disabled(disabled)
    .accessibilityLabel(label)
    .buttonStyle(.pressAnimation(scaleTo: 0.86))
  }

  private var searchResults: some View {
    let query = address.trimmingCharacters(in: .whitespacesAndNewlines)
    let ranked = store.search(query)
    let results = UIScreen.main.bounds.height <= 852 ? Array(ranked.prefix(4)) : ranked
    return ZStack(alignment: .topTrailing) {
      browserBackground
      if query.isEmpty {
        VStack(spacing: 24) {
          RText("􀊫", RainbowType(size: 34, lineHeight: 40, tracking: 0, weight: .heavy), token: .labelQuaternary, align: .center)
          RText(L.t("dapp_browser.search.find_apps_and_more"), .body17, weight: .heavy, token: .labelQuaternary)
        }
        .foregroundStyle(RColor.labelQuaternary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onTapGesture { addressFocused = false }
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            if let first = results.first { searchRow(first, highlighted: true) }
            if !results.isEmpty {
              HStack(spacing: 6) {
                RText("􀊫", RainbowType(size: 15, lineHeight: 18, tracking: 0, weight: .heavy), token: .labelSecondary, align: .center).frame(width: 20)
                RText(L.t("dapp_browser.search.more_results"), .title20, weight: .heavy)
              }.padding(.leading, 8).padding(.top, 20)
            }
            Button {
              if let url = BrowserSearch.url(for: query) { store.open(url.absoluteString); addressFocused = false }
            } label: {
              searchRowContent(name: "\(L.t("dapp_browser.search.search")) \"\(query)\"", detail: "Google", image: nil, google: true)
            }
            .background(results.isEmpty ? RColor.fill : .clear, in: RoundedRectangle(cornerRadius: 18))
            .overlay {
              if results.isEmpty {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                  .strokeBorder(colorScheme == .dark ? RColor.separatorSecondary : RColor.separatorTertiary, lineWidth: 4 / 3)
              }
            }
            .buttonStyle(.pressAnimation(scaleTo: 0.95))
            ForEach(Array(results.dropFirst())) { site in searchRow(site, highlighted: false) }
          }
          .padding(.horizontal, 16)
          .padding(.top, 42)
        }
      }
      Button { addressFocused = false } label: {
        RText("􀆄", RainbowType(size: 15, lineHeight: 18, tracking: 0, weight: .heavy), token: .labelSecondary, align: .center).frame(width: 32, height: 32)
          .background(RColor.fill, in: Circle())
      }.accessibilityLabel(L.t("button.close")).padding(.trailing, 16)
    }
  }

  private func searchRow(_ site: BrowserSite, highlighted: Bool) -> some View {
    Button {
      store.open(site.url)
      addressFocused = false
    } label: {
      if highlighted {
        searchRowContent(name: site.name, detail: site.name == address ? site.url : (URL(string: site.url)?.host ?? site.url), image: site.image)
          .rainbowBackground(.fill, in: RoundedRectangle(cornerRadius: 18))
          .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(RColor.separatorSecondary, lineWidth: 4 / 3))
      } else {
        searchRowContent(name: site.name, detail: URL(string: site.url)?.host ?? site.url, image: site.image)
      }
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.95))
  }

  private func searchRowContent(name: String, detail: String, image: String?, google: Bool = false) -> some View {
    HStack(spacing: 12) {
      ZStack {
        if google {
          Color.white
          Image("GoogleSearchIcon").resizable().scaledToFit().frame(width: 30, height: 30)
        } else if let image, let url = URL(string: image) {
          AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
        } else {
          Text("\u{1003AD}").font(.system(size: 28, weight: .black)).foregroundStyle(RColor.labelQuaternary)
        }
      }.frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 10))
      VStack(alignment: .leading, spacing: 10) {
        RText(name, .body17, weight: .bold, numberOfLines: 1)
        RText(detail, .caption13, weight: .bold, token: .labelTertiary, numberOfLines: 1)
      }
      Spacer()
    }.padding(8).contentShape(Rectangle())
  }

  private var animatedTabs: some View {
    GeometryReader { geo in
      let size = geo.size
      let activeIndex = store.tabs.firstIndex(where: { $0.id == store.activeID }) ?? 0
      let rows = (store.tabs.count + 1) / 2
      let centeredOffset = BrowserTabAnimation.scrollCenter(index: activeIndex, count: store.tabs.count,
        size: size, screenHeight: UIScreen.main.bounds.height, bottomInset: geo.safeAreaInsets.bottom)
      let contentHeight = max(size.height + centeredOffset, CGFloat(rows) * BrowserTabAnimation.rowHeight(size) + geo.safeAreaInsets.bottom + 165 + 28)
      ScrollViewReader { proxy in
        ScrollView {
          ZStack(alignment: .top) {
            Color.clear.frame(height: contentHeight)
              .background(GeometryReader { position in
                Color.clear.preference(key: BrowserScrollOffsetKey.self,
                  value: -position.frame(in: .named("browserTabScroll")).minY)
              })
            VStack(spacing: 0) {
              Color.clear.frame(height: centeredOffset)
              Color.clear.frame(height: 1).id("center")
              Spacer(minLength: 0)
            }.frame(height: contentHeight, alignment: .top).allowsHitTesting(false)
            ForEach(Array(store.tabs.enumerated()), id: \.element.id) { index, tab in
              let transform = BrowserTabAnimation.transform(
                progress: tabViewProgress, index: index, activeIndex: activeIndex,
                count: store.tabs.count, size: size, switchState: switchState)
              tabSurface(tab, size: size)
                .frame(width: size.width, height: transform.height, alignment: .top)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: transform.borderRadius, style: .continuous))
                .overlay {
                  // WebViewBorder.tsx:26-57,68-82: dark mode draws a rounded border over non-homepage tabs,
                  // fading out as the tab overview appears.
                  if colorScheme == .dark, !tab.isHome {
                    RoundedRectangle(cornerRadius: transform.borderRadius, style: .continuous)
                      .strokeBorder(RColor.shellWhiteAlpha0_08, lineWidth: 4 / 3)
                      .opacity(max(0, 1 - min(100, tabViewProgress) / 100))
                      .allowsHitTesting(false)
                  }
                }
                .scaleEffect(transform.scale * (tabGestureScales[tab.id] ?? 1), anchor: .top)
                .offset(x: transform.x + (tabDragOffsets[tab.id] ?? 0),
                  y: transform.y + tabScrollOffset * (1 - min(1, max(0, tabViewProgress / 100))))
                .offset(x: transform.surroundingX)
                .animation(.interpolatingSpring(mass: 1.25, stiffness: 420, damping: 40),
                  value: transform.surroundingX)
                .opacity(transform.opacity)
                // styleUtils.ts:58,81-88 ties inactive-tab opacity directly to tab-view progress.
                .zIndex(tab.id == store.activeID ? 2 : 1)
                .allowsHitTesting(showingTabs || tab.id == store.activeID)
                .overlay(alignment: .top) {
                  if !(store.tabs.count == 1 && tab.isHome) {
                    tabCloseButton(tab, scale: transform.scale * (tabGestureScales[tab.id] ?? 1))
                      .frame(width: size.width * transform.scale, alignment: .trailing)
                      .offset(x: transform.x + transform.surroundingX + (tabDragOffsets[tab.id] ?? 0),
                        y: transform.y + tabScrollOffset * (1 - min(1, max(0, tabViewProgress / 100))))
                      // CloseTabButton.tsx:55-67 fades the active close control on exit.
                      .opacity(tab.id == store.activeID && !showingTabs ? 0 : 1)
                      .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.1), value: showingTabs)
                      .modifier(TabCloseButtonOpacity(progress: tabViewProgress, isActive: tab.id == store.activeID))
                      .allowsHitTesting(showingTabs)
                  }
                }
                .onTapGesture {
                  guard showingTabs, !closingTabs.contains(tab.id) else { return }
                  // BrowserTab.tsx:117-141 and useTabScreenshotProvider.ts:27-38 crossfade the selected snapshot.
                  snapshotTransitionID = tab.id
                  store.activeID = tab.id
                  setTabViewVisible(false)
                  DispatchQueue.main.async {
                    if snapshotTransitionID == tab.id { snapshotTransitionID = nil }
                  }
                }
                .simultaneousGesture(tabCloseGesture(tab, width: size.width))
                .allowsHitTesting(!closingTabs.contains(tab.id))
            }
          }
          .frame(width: size.width, height: contentHeight, alignment: .top)
          // DappBrowser.tsx:139-158 disables only the overview scroll view, not its sibling tabs.
          .background(BrowserOverviewScrollControl(isEnabled: showingTabs))
        }
        .coordinateSpace(name: "browserTabScroll")
        // DappBrowser.tsx:144-156 renders tabs as siblings of the scrolling surface.
        .scrollClipDisabled()
        .scrollIndicators(.hidden)
        .onPreferenceChange(BrowserScrollOffsetKey.self) { tabScrollOffset = $0 }
        .onAppear {
          browserSize = size
          if store.tabs.count > 4 { proxy.scrollTo("center", anchor: .top) }
        }
        .onChange(of: size) { _, value in browserSize = value }
        .onChange(of: recenterGeneration) { _, _ in
          if store.tabs.count > 4 { proxy.scrollTo("center", anchor: .top) }
        }
      }
    }
  }

  // TabViewToolbar.tsx:26-62: the bar is pinned over the bottom bar slot (container TAB_BAR_HEIGHT + 86, padding
  // top 20, horizontal 16), so its 44pt row sits 22pt above the tab bar; opacity progress/75, scale 0.95→1.
  private var tabViewToolbar: some View {
    HStack {
      tabViewToolbarButton(L.t("dapp_browser.menus.new_tab"), width: 44) {
        store.newTab()
        setTabViewVisible(false)
      } label: {
        RText("􀅼", RainbowType(size: 20, lineHeight: 24, tracking: 0, weight: .heavy), token: .label, align: .center)
      }
      Spacer()
      tabViewToolbarButton(L.t("button.done")) { setTabViewVisible(false) } label: {
        RText(L.t("button.done"), .title20, weight: .heavy, token: .label, align: .center).padding(.horizontal, 20)
      }
    }
    .padding(.horizontal, 16)
    .padding(.top, 22)
    .modifier(TabViewToolbarAnimation(progress: tabViewProgress))
    .allowsHitTesting(showingTabs)
    .accessibilityHidden(!showingTabs)
  }

  // TabViewToolbar.tsx:105-181 BaseButton: 44pt capsule, 8pt bled press target, light shadows.
  private func tabViewToolbarButton<Label: View>(_ accessibility: String, width: CGFloat? = nil,
                                                 action: @escaping () -> Void,
                                                 @ViewBuilder label: () -> Label) -> some View {
    Button(action: action) {
      label()
        .frame(width: width, height: 44)
        .modifier(BrowserButtonChrome(shape: Capsule(style: .continuous), lightShadows: true))
        .padding(8)
        .contentShape(Rectangle())
    }
    .padding(-8)
    .buttonStyle(.pressAnimation())
    .accessibilityLabel(accessibility)
  }

  private func tabSurface(_ tab: BrowserTab, size: CGSize) -> some View {
    ZStack {
      RColor.surfacePrimaryElevated
      if tab.isHome {
        BrowserHomepage(store: store)
          // Homepage.tsx:87-97 scrolls independently; thumbnails belong to the overview.
          .scrollDisabled(showingTabs)
      } else if tab.id == store.activeID {
        BrowserWebView(tab: tab, store: store) { router.present(.noNeedWC) }
          // useAnimatedTab.ts:150-155 reserves the extra height below the WebView
          // until the toolbar collapses; the available tab height already grows then.
          .frame(width: size.width, height: size.height)
        if let screenshot = tab.screenshot,
           store.screenshotURLs[tab.id] == tab.url?.absoluteString {
          Image(uiImage: screenshot).resizable().scaledToFit()
            .frame(width: size.width, height: size.height, alignment: .top)
            // useTabScreenshotProvider.ts:27-38 crossfades the active snapshot back to its live web view.
            .opacity(snapshotTransitionID == tab.id || (showingTabs &&
              Date().timeIntervalSince(store.screenshotDates[tab.id] ?? .distantPast) < 60) ? 1 : 0)
            .animation(.interpolatingSpring(mass: 0.8, stiffness: 800, damping: 42), value: showingTabs)
            .animation(.interpolatingSpring(mass: 0.8, stiffness: 800, damping: 42), value: snapshotTransitionID)
            .allowsHitTesting(false)
        }
        if tab.error != nil {
          VStack(spacing: 0) {
            Text("🫠").font(.system(size: 28))
            RText(L.t("dapp_browser.error.title"), .title20, weight: .bold)
              .padding(.top, 9)
            RText(L.t("dapp_browser.error.default_msg"), .sub15, token: .labelSecondary, align: .center)
              .padding(.horizontal, 12)
              .padding(.top, 16)
              .padding(.bottom, 35)
          }
          .padding(40)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(RColor.surfacePrimary)
        }
      } else if let screenshot = tab.screenshot, store.screenshotURLs[tab.id] == tab.url?.absoluteString {
        Image(uiImage: screenshot).resizable().scaledToFit()
          .frame(width: size.width, height: size.height, alignment: .top)
      }
    }
  }

  private func tabCloseButton(_ tab: BrowserTab, scale: CGFloat) -> some View {
    let iconSize: CGFloat = (store.tabs.count > 1 ? 28 : 17) * scale
    return Button { animateCloseTab(tab) } label: {
      RText("􀆄", RainbowType(size: iconSize, lineHeight: iconSize, tracking: 0, weight: .bold), token: .labelTertiary, align: .center)
        .frame(width: 22, height: 22)
        .background {
          BrowserCloseBlur(style: colorScheme == .dark
            ? (store.tabs.count > 1 ? .systemMaterialDark : .systemChromeMaterialDark)
            : .systemMaterialLight)
          .overlay(RColor.fillSecondary)
          .clipShape(Circle())
        }
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
    .accessibilityLabel(L.t("dapp_browser.menus.close_tab"))
  }

  private func tabCloseGesture(_ tab: BrowserTab, width: CGFloat) -> some Gesture {
    DragGesture(minimumDistance: 4)
      .onChanged { value in
        guard showingTabs, !closingTabs.contains(tab.id),
              abs(value.translation.width) >= abs(value.translation.height) * 1.5 else { return }
        if draggingTab != tab.id {
          draggingTab = tab.id
          // useAnimatedTab.ts:78-82 animates gesture scale with tabPressConfig.
          withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.8)) {
            tabGestureScales[tab.id] = 1.1
          }
        }
        tabDragOffsets[tab.id] = value.translation.width
      }
      .onEnded { value in
        guard draggingTab == tab.id else { return }
        draggingTab = nil
        let velocity = (value.predictedEndTranslation.width - value.translation.width) / 0.2
        let threshold = BrowserTabAnimation.columnWidth(width) / 2 + 20
        if ((value.translation.width < -threshold && velocity <= 0) || velocity < -500)
            && !(store.tabs.count == 1 && tab.isHome) {
          animateCloseTab(tab, velocity: velocity)
        } else {
          withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.8)) {
            tabDragOffsets[tab.id] = 0
            tabGestureScales[tab.id] = 1
          }
        }
      }
  }

  private func setTabViewVisible(_ visible: Bool) {
    showingTabs = visible
    withAnimation(.spring(duration: 0.8, bounce: 0.18), completionCriteria: .removed) {
      tabViewProgress = visible ? 100 : 0
      store.tabViewProgress = tabViewProgress
    } completion: {
      guard showingTabs == visible else { return }
      if visible { store.captureScreenshotIfNeeded(store.active) }
      else { recenterGeneration += 1 }
    }
  }


  private var tabSwitchGesture: some Gesture {
    DragGesture(minimumDistance: 16)
      .onChanged { value in
        guard !addressFocused, !showingTabs else { return }
        if switchState.phase != .active {
          switchState = BrowserTabSwitchState(phase: .active)
          let id = UUID()
          switchGestureID = id
          // RN useTabSwitchGestures.ts:24 sets the tab-switch hold threshold.
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard switchGestureID == id, switchState.phase == .active else { return }
            withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 800, damping: 42)) {
              switchState.held = true
            }
          }
        }
        if switchState.translationX == 0 && value.translation.width != 0 {
          store.captureScreenshotIfNeeded(store.active)
        }
        switchState.translationX = value.translation.width
        switchState.gestureProgress = BrowserTabAnimation.gestureProgress(
          translationY: value.translation.height, count: store.tabs.count, size: browserSize)
        if abs(value.translation.width * 1.25) > 40 && switchState.gestureProgress < 5 {
          switchState.held = true
        }
      }
      .onEnded { value in
        guard switchState.phase == .active else { return }
        switchGestureID = UUID()
        let size = browserSize
        let progress = switchState.gestureProgress
        let velocityX = (value.predictedEndTranslation.width - value.translation.width) / 0.2
        let velocityY = (value.predictedEndTranslation.height - value.translation.height) / 0.2
        let horizontal = progress < 70 && abs(velocityX * 0.75) > abs(velocityY)
        let index = store.tabs.firstIndex(where: { $0.id == store.activeID }) ?? 0
        let canCreate = index == store.tabs.count - 1 && !store.active.isHome
        let maximum = store.tabs.count - (canCreate ? 0 : 1)
        let effective = max(0, min(maximum,
          index + Int((-switchState.translationX * 1.25 / (size.width + 40)).rounded())))
        let swipePrevious = horizontal && velocityX > 300
        let swipeNext = horizontal && velocityX < -300
        let beyondThreshold = progress > 25
        let previous = index > 0 && ((swipePrevious && effective <= index) ||
          (!swipeNext && effective < index && !beyondThreshold))
        let next = index < maximum && ((swipeNext && effective >= index) ||
          (!swipePrevious && effective > index && !beyondThreshold))
        let target = index + (previous ? -1 : (next ? 1 : 0))
        let didSwipeUp = !horizontal && (abs(switchState.translationX) <= 5 || progress > 0) && velocityY < -400
        let didSwipeDown = !horizontal && progress > 0 && velocityY > 400
        let entering = didSwipeUp || (!didSwipeDown && !previous && !next && beyondThreshold)
        if target == store.tabs.count {
          let previousID = store.activeID
          store.newTab()
          store.activeID = previousID
        }
        let targetID = store.tabs[target].id
        switchState.pendingOffset = target - index
        switchState.held = false
        switchState.phase = entering ? .entering : .exiting
        showingTabs = entering
        let spring: Animation = didSwipeUp || didSwipeDown || previous || next
          ? .interpolatingSpring(mass: 1.4, stiffness: 350, damping: 36)
          : .interpolatingSpring(mass: 1.25, stiffness: 420, damping: 40)
        withAnimation(spring, completionCriteria: .removed) {
          switchState.translationX = -CGFloat(target - index) * (size.width + 40) / 1.25
          switchState.gestureProgress = entering ? 100 : 0
          tabViewProgress = entering ? 100 : 0
          store.tabViewProgress = tabViewProgress
        } completion: {
          store.activeID = targetID
          switchState = BrowserTabSwitchState()
          if entering {
            if showingTabs { store.captureScreenshotIfNeeded(store.active) }
          } else if !showingTabs {
            recenterGeneration += 1
          }
        }
      }
  }


  private func openRequestedURL() {
    guard store.restored, let requestedURL = store.requestedURL else { return }
    store.requestedURL = nil
    store.newTab()
    store.open(requestedURL.absoluteString)
  }


  private func animateCloseTab(_ tab: BrowserTab, velocity: CGFloat? = nil) {
    guard !closingTabs.contains(tab.id), let index = store.tabs.firstIndex(where: { $0.id == tab.id }) else { return }
    closingTabs.insert(tab.id)
    let width = UIScreen.main.bounds.width
    let destination: CGFloat
    if let velocity {
      destination = -min(max(width, width + abs(velocity * 0.2)), 1200)
    } else {
      destination = index.isMultiple(of: 2) && store.tabs.count > 1 ? -width / 1.5 : -width
    }
    // useBrowserScrollView.ts:80-115 and useAnimatedTab.ts:78-105 use tabPressConfig.
    withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.8), completionCriteria: .removed) {
      tabDragOffsets[tab.id] = destination
      tabGestureScales[tab.id] = 1
    } completion: {
      store.closeTab(tab.id)
      tabDragOffsets.removeValue(forKey: tab.id)
      tabGestureScales.removeValue(forKey: tab.id)
      closingTabs.remove(tab.id)
    }
  }


  private func syncAddress() {
    guard !store.active.isHome, let url = store.active.url else { address = ""; return }
    if BrowserSearch.isSearch(url) {
      address = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "q" })?.value ?? ""
    } else {
      address = url.host?.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression) ?? url.absoluteString
    }
  }
}

private struct BrowserOverviewScrollControl: UIViewRepresentable {
  let isEnabled: Bool

  func makeUIView(context: Context) -> ScrollControlView {
    let view = ScrollControlView()
    view.isUserInteractionEnabled = false
    return view
  }

  func updateUIView(_ view: ScrollControlView, context: Context) {
    view.isEnabled = isEnabled
  }

  final class ScrollControlView: UIView {
    var isEnabled = false {
      didSet { updateScrollView() }
    }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      updateScrollView()
    }

    private func updateScrollView() {
      guard window != nil else { return }
      var ancestor = superview
      while let current = ancestor {
        if let scrollView = current as? UIScrollView {
          scrollView.isScrollEnabled = isEnabled
          break
        }
        ancestor = current.superview
      }
    }
  }
}

// Search.tsx:45-48 and CloseTabButton.tsx:55-67 interpolate from the shared progress.
private struct BrowserBarOpacity: AnimatableModifier {
  var progress: CGFloat
  var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  func body(content: Content) -> some View {
    content.opacity(min(1, max(0, 1 - progress / 75)))
  }
}

private struct TabCloseButtonOpacity: AnimatableModifier {
  var progress: CGFloat
  let isActive: Bool
  var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  func body(content: Content) -> some View {
    content.opacity(isActive ? min(1, max(0, (progress - 80) / 20)) : min(1, max(0, progress / 100)))
  }
}

private struct TabViewBackgroundOpacity: AnimatableModifier {
  var progress: CGFloat
  var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  func body(content: Content) -> some View {
    content.opacity(min(1, max(0, progress / 100)))
  }
}

private struct TabViewToolbarAnimation: AnimatableModifier {
  var progress: CGFloat
  var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  func body(content: Content) -> some View {
    content
      .opacity(min(1, max(0, progress / 75)))
      .scaleEffect(0.95 + 0.05 * progress / 100)
  }
}

// SearchInput.tsx:363-365,446-455; TabButton.tsx:53-55,218-240; TabViewToolbar.tsx:117-181: 20-intensity blur under
// dark fillSecondary / light white@0.9 with a dark-mode 4/3 separatorSecondary border.
// DappBrowserShadows.tsx:14-55,142-157: grey100 shadows y2 r3 and y8 r12 (dark 0.2/0.3, light 0.02/0.06 or 0.04/0.08).
private struct BrowserButtonChrome<S: InsettableShape>: ViewModifier {
  @Environment(\.colorScheme) private var colorScheme
  let shape: S
  let lightShadows: Bool
  var hideDarkModeShadows = false

  func body(content: Content) -> some View {
    let dark = colorScheme == .dark
    let shadows = !(dark && hideDarkModeShadows)
    content.background {
      shape
        .fill(dark ? RColor.fillSecondary : RColor.shellWhite.opacity(0.9))
        .background(BrowserCloseBlur(style: dark ? .systemUltraThinMaterialDark : .systemUltraThinMaterialLight).clipShape(shape))
        .overlay(shape.strokeBorder(dark ? RColor.separatorSecondary : .clear, lineWidth: 4 / 3))
        .shadow(color: RColor.shellBlack.opacity(shadows ? (dark ? 0.2 : lightShadows ? 0.02 : 0.04) : 0), radius: 3, y: 2)
        .shadow(color: RColor.shellBlack.opacity(shadows ? (dark ? 0.3 : lightShadows ? 0.06 : 0.08) : 0), radius: 12, y: 8)
    }
  }
}

private struct BrowserCloseBlur: UIViewRepresentable {
  let style: UIBlurEffect.Style

  func makeUIView(context: Context) -> UIVisualEffectView {
    UIVisualEffectView(effect: UIBlurEffect(style: style))
  }

  func updateUIView(_ view: UIVisualEffectView, context: Context) {
    view.effect = UIBlurEffect(style: style)
  }
}
