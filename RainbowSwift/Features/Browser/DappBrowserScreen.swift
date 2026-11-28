// Port of src/features/dapp-browser/screens/DappBrowser.tsx
// Dimensions.ts:7–17,50; BrowserTab.tsx:269–294; ProgressBar.tsx:18–54.
// Search.tsx:50–71,148–167; SearchInput.tsx:308–331,411–480; SearchResults.tsx:167–249.
// SearchInput.tsx:207-215,323-328,465-476; SearchResults.tsx:182-192,233-236; TabButton.tsx:88-127.
import SwiftUI

private enum BrowserSession {
  static var restored = false
  static let key = "browserOpenTabs"
}

private struct SavedBrowserTab: Codable, Equatable {
  var id: UUID? = nil
  let url: String?
  let isHome: Bool
  var screenshot: String? = nil
  var title: String? = nil
  var favicon: String? = nil
  var screenshotURL: String? = nil
  var screenshotDate: Date? = nil
}

private struct SavedBrowserSession: Codable, Equatable {
  let tabs: [SavedBrowserTab]
  let activeIndex: Int
}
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
  private var browserBackground: Color { colorScheme == .dark ? .black : Color(hex: 0xF7F7F9) }
  @State private var store = BrowserStore.shared
  @State private var address = ""
  @State private var showingTabs = false
  @State private var tabViewProgress: CGFloat = 0
  @State private var switchState = BrowserTabSwitchState()
  @State private var switchGestureID = UUID()
  @State private var browserSize = CGSize.zero
  @State private var tabScrollOffset: CGFloat = 0
  @State private var recenterGeneration = 0
  @State private var showingControlPanel = false
  @State private var screenshotPaths: [UUID: String] = [:]
  @State private var screenshotURLs: [UUID: String] = [:]
  @State private var screenshotDates: [UUID: Date] = [:]
  @State private var tabDragOffsets: [UUID: CGFloat] = [:]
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
        if addressFocused { searchResults }
      }
      .accessibilityIdentifier("browser-screen")
      toolbar
        .overlay(alignment: .bottom) {
          if !addressFocused, !store.active.isHome, store.active.isLoading {
            GeometryReader { geo in
              Capsule().fill(app.accentColor).frame(width: geo.size.width * store.active.progress)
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
        .opacity(showingTabs ? 0 : 1)
        .allowsHitTesting(!showingTabs)
        .accessibilityHidden(showingTabs)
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
      DappProvider.shared.updateAccount(app.account)
      restoreTabs()
      openRequestedURL()
    }
    .task {
      try? await Task.sleep(for: .seconds(10))
      guard !Task.isCancelled else { return }
      pruneScreenshots()
    }
    .onChange(of: app.account) { _, account in DappProvider.shared.updateAccount(account) }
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
    .onChange(of: savedSession) { _, session in
      if BrowserSession.restored, let data = try? JSONEncoder().encode(session) {
        UserDefaults.standard.set(data, forKey: BrowserSession.key)
      }
    }
    .onChange(of: scenePhase) { _, phase in
      if phase != .active { captureScreenshot(store.active) }
    }
    .onChange(of: addressFocused) { _, focused in
      if focused {
        store.active.toolbarCollapsed = false
        if !store.active.isHome, let url = store.active.url { address = url.absoluteString }
        DispatchQueue.main.async { UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil) }
      } else { syncAddress() }
    }
    .fullScreenCover(isPresented: $showingControlPanel) {
      DappControlPanel(origin: store.active.isHome ? nil : store.active.url)
        .presentationBackground(.clear)
    }
    .sheet(item: Binding(get: { store.requestQueue.current }, set: { _ in })) { request in
      DappRequestPresenter(request: request, queue: store.requestQueue)
        .id(request.id)
        .interactiveDismissDisabled()
    }
  }

  private var toolbar: some View {
    HStack(spacing: 12) {
      if !addressFocused, let account = app.account {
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
            } else if !addressFocused && !store.active.isHome {
              RText(address, .body17, weight: .bold, token: .label, numberOfLines: 1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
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
      .background {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .fill(.ultraThinMaterial)
          .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RColor.fillSecondary))
          .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(colorScheme == .dark ? RColor.separatorSecondary : .clear, lineWidth: 4 / 3))
      }
      Button {
        if addressFocused { addressFocused = false }
        else { setTabViewVisible(true) }
      } label: {
        RText(addressFocused ? "􀆈" : "􀐅", RainbowType(size: 17, lineHeight: 20, tracking: 0, weight: .heavy),
              weight: .heavy, token: addressFocused ? .labelSecondary : .label, align: .center)
          .frame(width: 44, height: 44)
          .background {
            Circle()
              .fill(.ultraThinMaterial)
              .overlay(Circle().fill(RColor.fillSecondary))
              .overlay(Circle().strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.08 : 0), lineWidth: 1))
          }
      }
      .accessibilityLabel(addressFocused ? L.t("button.done") : "Tabs")
      .contextMenu {
        if !addressFocused {
          if store.tabs.count > 1 {
            Button(store.tabs.count == 2 ? L.t("dapp_browser.menus.close_both_tabs") : L.t("dapp_browser.menus.close_all_tabs", ["numberOfClosableTabs": String(store.tabs.count)]), systemImage: "xmark", role: .destructive) {
              for tab in store.tabs { closeTab(tab) }
            }
          }
          if !store.active.isHome || store.tabs.count > 1 {
            Button(L.t("dapp_browser.menus.close_this_tab"), systemImage: "xmark", role: .destructive) { closeTab(store.active) }
          }
          Button(L.t("dapp_browser.menus.new_tab"), systemImage: "plus.square.on.square") { store.newTab() }
        }
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.86))
    }
    .padding(.horizontal, 16)
    .frame(height: 88)
    .background(browserBackground)
    .simultaneousGesture(tabSwitchGesture)
  }

  private var siteMenu: some View {
    Menu {
      Button(L.t("dapp_browser.menus.close_tab"), systemImage: "xmark", role: .destructive) { closeTab(store.active) }
      if let url = store.active.url {
        ShareLink(item: url) { Label(L.t("dapp_browser.menus.share"), systemImage: "square.and.arrow.up") }
        if !(url.host == "www.google.com" && url.path == "/search") {
          let site = menuFavorite(url)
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

  private func menuFavorite(_ url: URL) -> BrowserSite {
    let host = url.host ?? url.absoluteString
    let formatted = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    let parts = formatted.split(separator: ".", omittingEmptySubsequences: false)
    let name: String
    if parts.count > 2 && parts[parts.count - 2].count <= 2 {
      let part = String(parts[parts.count - 3])
      name = part.prefix(1).uppercased() + part.dropFirst()
    } else if parts.count >= 2 {
      let part = String(parts[parts.count - 2])
      name = part.prefix(1).uppercased() + part.dropFirst()
    } else {
      name = formatted
    }
    return BrowserSite(name: name, url: formatted,
      image: store.active.favicon ?? "https://\(formatted)/apple-touch-icon.png")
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
    let results = store.search(query)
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
              var components = URLComponents(string: "https://www.google.com/search")!
              components.queryItems = [URLQueryItem(name: "q", value: query)]
              if let url = components.url { store.open(url.absoluteString); addressFocused = false }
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
                .scaleEffect(transform.scale, anchor: .top)
                .offset(x: transform.x + (tabDragOffsets[tab.id] ?? 0),
                  y: transform.y + tabScrollOffset * (1 - min(1, max(0, tabViewProgress / 100))))
                .offset(x: transform.surroundingX)
                .animation(.interpolatingSpring(mass: 1.25, stiffness: 420, damping: 40),
                  value: transform.surroundingX)
                .opacity(transform.opacity)
                .animation((switchState.held && abs(switchState.translationX * 1.25) > 40 && switchState.gestureProgress < 5)
                  ? nil : .interpolatingSpring(mass: 0.8, stiffness: 800, damping: 42),
                  value: transform.opacity)
                .zIndex(tab.id == store.activeID ? 2 : 1)
                .allowsHitTesting(showingTabs || tab.id == store.activeID)
                .overlay(alignment: .top) {
                  if showingTabs && !(store.tabs.count == 1 && tab.isHome) {
                    tabCloseButton(tab, scale: transform.scale)
                      .frame(width: size.width * transform.scale, alignment: .trailing)
                      .offset(x: transform.x + transform.surroundingX + (tabDragOffsets[tab.id] ?? 0),
                        y: transform.y + tabScrollOffset * (1 - min(1, max(0, tabViewProgress / 100))))
                  }
                }
                .onTapGesture {
                  guard showingTabs else { return }
                  store.activeID = tab.id
                  setTabViewVisible(false)
                }
                .simultaneousGesture(tabCloseGesture(tab, width: size.width))
            }
          }
          .frame(width: size.width, height: contentHeight, alignment: .top)
        }
        .coordinateSpace(name: "browserTabScroll")
        .scrollDisabled(!showingTabs)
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
    .overlay(alignment: .bottom) {
      HStack {
        iconButton(L.t("dapp_browser.menus.new_tab"), image: "􀅼") {
          store.newTab()
          setTabViewVisible(false)
        }
        Spacer()
        Button(L.t("button.done")) { setTabViewVisible(false) }
          .font(.custom(RainbowWeight.heavy.rawValue, size: 20))
          .padding(.horizontal, 20).frame(height: 44)
          .background(RColor.fillSecondary, in: Capsule())
      }
      .padding(16)
      .modifier(TabViewToolbarAnimation(progress: tabViewProgress))
      .allowsHitTesting(showingTabs)
      .accessibilityHidden(!showingTabs)
    }
  }

  private func tabSurface(_ tab: BrowserTab, size: CGSize) -> some View {
    ZStack {
      RColor.surfacePrimaryElevated
      if tab.isHome {
        BrowserHomepage(store: store)
      } else if tab.id == store.activeID {
        BrowserWebView(tab: tab, store: store) { router.present(.noNeedWC) }
          .frame(width: size.width, height: size.height + (showingTabs ? 62 : 0))
        if showingTabs, let screenshot = tab.screenshot,
           screenshotURLs[tab.id] == tab.url?.absoluteString,
           Date().timeIntervalSince(screenshotDates[tab.id] ?? .distantPast) < 60 {
          Image(uiImage: screenshot).resizable().scaledToFit()
            .frame(width: size.width, height: size.height + 62, alignment: .top)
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
      } else if let screenshot = tab.screenshot, screenshotURLs[tab.id] == tab.url?.absoluteString {
        Image(uiImage: screenshot).resizable().scaledToFit()
          .frame(width: size.width, height: size.height + 62, alignment: .top)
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
        guard showingTabs, abs(value.translation.width) >= abs(value.translation.height) * 1.5 else { return }
        draggingTab = tab.id
        tabDragOffsets[tab.id] = value.translation.width
      }
      .onEnded { value in
        guard draggingTab == tab.id else { return }
        draggingTab = nil
        let velocity = (value.predictedEndTranslation.width - value.translation.width) / 0.2
        let threshold = BrowserTabAnimation.columnWidth(width) / 2 + 20
        if ((value.translation.width < -threshold && velocity <= 0) || velocity < -500)
            && !(store.tabs.count == 1 && tab.isHome) {
          animateCloseTab(tab)
        } else {
          withAnimation(.easeOut(duration: 0.8)) { tabDragOffsets[tab.id] = 0 }
        }
      }
  }

  private func setTabViewVisible(_ visible: Bool) {
    showingTabs = visible
    withAnimation(.spring(duration: 0.8, bounce: 0.18), completionCriteria: .removed) {
      tabViewProgress = visible ? 100 : 0
    } completion: {
      guard showingTabs == visible else { return }
      if visible { captureScreenshotIfNeeded(store.active) }
      else { recenterGeneration += 1 }
    }
  }

  private func captureScreenshotIfNeeded(_ tab: BrowserTab) {
    guard !tab.isHome, !tab.isLoading,
      tab.screenshot == nil || screenshotURLs[tab.id] != tab.url?.absoluteString ||
        Date().timeIntervalSince(screenshotDates[tab.id] ?? .distantPast) >= 60 else { return }
    captureScreenshot(tab)
  }

  private var tabSwitchGesture: some Gesture {
    DragGesture(minimumDistance: 16)
      .onChanged { value in
        guard !addressFocused, !showingTabs else { return }
        if switchState.phase != .active {
          switchState = BrowserTabSwitchState(phase: .active)
          let id = UUID()
          switchGestureID = id
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard switchGestureID == id, switchState.phase == .active else { return }
            withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 800, damping: 42)) {
              switchState.held = true
            }
          }
        }
        if switchState.translationX == 0 && value.translation.width != 0 {
          captureScreenshotIfNeeded(store.active)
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
        } completion: {
          store.activeID = targetID
          switchState = BrowserTabSwitchState()
          if entering {
            if showingTabs { captureScreenshotIfNeeded(store.active) }
          } else if !showingTabs {
            recenterGeneration += 1
          }
        }
      }
  }

  private var savedSession: SavedBrowserSession {
    SavedBrowserSession(
      tabs: store.tabs.map { SavedBrowserTab(id: $0.id, url: $0.url?.absoluteString, isHome: $0.isHome,
        screenshot: screenshotPaths[$0.id], title: $0.title, favicon: $0.favicon,
        screenshotURL: screenshotURLs[$0.id], screenshotDate: screenshotDates[$0.id]) },
      activeIndex: store.tabs.firstIndex(where: { $0.id == store.activeID }) ?? 0
    )
  }

  private func openRequestedURL() {
    guard BrowserSession.restored, let requestedURL = store.requestedURL else { return }
    store.requestedURL = nil
    store.newTab()
    store.open(requestedURL.absoluteString)
  }

  private func restoreTabs() {
    guard let data = UserDefaults.standard.data(forKey: BrowserSession.key),
          let session = try? JSONDecoder().decode(SavedBrowserSession.self, from: data),
          !session.tabs.isEmpty else { BrowserSession.restored = true; return }
    if BrowserSession.restored {
      for saved in session.tabs {
        guard let id = saved.id, let tab = store.tabs.first(where: { $0.id == id }),
              let name = saved.screenshot, saved.screenshotURL == tab.url?.absoluteString else { continue }
        if let image = UIImage(contentsOfFile: Self.screenshotDirectory.appendingPathComponent(name).path) {
          tab.screenshot = image
          screenshotPaths[id] = name
          screenshotURLs[id] = saved.screenshotURL
          screenshotDates[id] = saved.screenshotDate
        }
      }
      return
    }
    defer { BrowserSession.restored = true }
    for (index, saved) in session.tabs.enumerated() {
      if index > 0 { store.newTab() }
      if !saved.isHome, let url = saved.url { store.open(url) }
      let tab = store.active
      if let id = saved.id { tab.id = id; store.activeID = id }
      tab.title = saved.title ?? ""
      tab.favicon = saved.favicon
      if let name = saved.screenshot, saved.screenshotURL == saved.url {
        let file = Self.screenshotDirectory.appendingPathComponent(name)
        tab.screenshot = UIImage(contentsOfFile: file.path)
        if tab.screenshot != nil {
          screenshotPaths[tab.id] = name
          screenshotURLs[tab.id] = saved.screenshotURL
          screenshotDates[tab.id] = saved.screenshotDate
        }
      }
    }
    store.activeID = store.tabs[min(max(session.activeIndex, 0), store.tabs.count - 1)].id
    syncAddress()
  }

  private static var screenshotDirectory: URL {
    FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("BrowserScreenshots", isDirectory: true)
  }

  private func animateCloseTab(_ tab: BrowserTab) {
    withAnimation(.easeOut(duration: 0.8)) {
      tabDragOffsets[tab.id] = -UIScreen.main.bounds.width
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
      closeTab(tab)
      tabDragOffsets.removeValue(forKey: tab.id)
    }
  }

  private func captureScreenshot(_ tab: BrowserTab) {
    guard !tab.isHome, let url = tab.url?.absoluteString else { return }
    tab.webView.takeSnapshot(with: nil) { image, _ in
      guard let image, tab.url?.absoluteString == url, !tab.isHome,
            store.tabs.contains(where: { $0.id == tab.id }),
            let data = image.jpegData(compressionQuality: 0.8) else { return }
      do {
        try FileManager.default.createDirectory(at: Self.screenshotDirectory, withIntermediateDirectories: true)
        let oldName = screenshotPaths[tab.id]
        let name = "screenshot-\(UUID().uuidString).jpg"
        try data.write(to: Self.screenshotDirectory.appendingPathComponent(name), options: .atomic)
        tab.screenshot = image
        screenshotPaths[tab.id] = name
        screenshotURLs[tab.id] = url
        screenshotDates[tab.id] = Date()
        if let oldName { try? FileManager.default.removeItem(at: Self.screenshotDirectory.appendingPathComponent(oldName)) }
      } catch {
        tab.screenshot = image
      }
    }
  }

  private func pruneScreenshots() {
    for tab in store.tabs {
      guard let name = screenshotPaths[tab.id], screenshotURLs[tab.id] != tab.url?.absoluteString || tab.isHome else { continue }
      try? FileManager.default.removeItem(at: Self.screenshotDirectory.appendingPathComponent(name))
      screenshotPaths.removeValue(forKey: tab.id)
      screenshotURLs.removeValue(forKey: tab.id)
      screenshotDates.removeValue(forKey: tab.id)
      tab.screenshot = nil
    }
    let defaults = UserDefaults.standard
    let key = "browserScreenshotLastCleanup"
    guard Date().timeIntervalSince1970 - defaults.double(forKey: key) >= 86400,
          let files = try? FileManager.default.contentsOfDirectory(at: Self.screenshotDirectory, includingPropertiesForKeys: nil) else { return }
    let retained = Set(screenshotPaths.values)
    for file in files where file.lastPathComponent.hasPrefix("screenshot-") && !retained.contains(file.lastPathComponent) {
      try? FileManager.default.removeItem(at: file)
    }
    defaults.set(Date().timeIntervalSince1970, forKey: key)
  }

  private func closeTab(_ tab: BrowserTab) {
    if let name = screenshotPaths.removeValue(forKey: tab.id) {
      try? FileManager.default.removeItem(at: Self.screenshotDirectory.appendingPathComponent(name))
    }
    screenshotURLs.removeValue(forKey: tab.id)
    screenshotDates.removeValue(forKey: tab.id)
    store.closeTab(tab.id)
  }

  private func syncAddress() {
    guard !store.active.isHome, let url = store.active.url else { address = ""; return }
    if url.host == "www.google.com", url.path == "/search" {
      address = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "q" })?.value ?? ""
    } else {
      address = url.host?.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression) ?? url.absoluteString
    }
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

private struct BrowserCloseBlur: UIViewRepresentable {
  let style: UIBlurEffect.Style

  func makeUIView(context: Context) -> UIVisualEffectView {
    UIVisualEffectView(effect: UIBlurEffect(style: style))
  }

  func updateUIView(_ view: UIVisualEffectView, context: Context) {
    view.effect = UIBlurEffect(style: style)
  }
}
