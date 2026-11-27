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
  let url: String?
  let isHome: Bool
  var screenshot: String? = nil
  var title: String? = nil
  var favicon: String? = nil
  var screenshotURL: String? = nil
}

private struct SavedBrowserSession: Codable, Equatable {
  let tabs: [SavedBrowserTab]
  let activeIndex: Int
}

struct DappBrowserScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  private var browserBackground: Color { colorScheme == .dark ? .black : Color(hex: 0xF7F7F9) }
  @State private var store = BrowserStore.shared
  @State private var address = ""
  @State private var showingTabs = false
  @State private var showingControlPanel = false
  @State private var screenshotPaths: [UUID: String] = [:]
  @State private var screenshotURLs: [UUID: String] = [:]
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
        if store.active.isHome {
          BrowserHomepage(store: store)
        } else {
          GeometryReader { geo in
            BrowserWebView(tab: store.active, store: store)
              .id(store.active.id)
              .frame(width: geo.size.width, height: geo.size.height + 62)
          }
          .background(RColor.listPanelBackground)
          .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
          if let error = store.active.error {
            VStack(spacing: 12) {
              RText(L.t("dapp_browser.error.title"), .title20, weight: .heavy)
              RText(error, .sub15, token: .labelSecondary, align: .center)
              Button("Reload") { store.active.webView.reload() }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(browserBackground)
          }
        }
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
        .padding(.bottom, addressFocused ? max(0, keyboardHeight - TabBarMetrics.height) : 0)
    }
    .background(browserBackground.ignoresSafeArea())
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
    .onChange(of: app.account) { _, account in DappProvider.shared.updateAccount(account) }
    .onChange(of: store.requestedURL) { _, _ in openRequestedURL() }
    .task {
      async let trending: Void = store.fetchTrending()
      async let apps: Void = store.fetchSearchableApps()
      _ = await (trending, apps)
    }
    .task(id: app.account?.address) {
      if let address = app.account?.address { await store.fetchFeatured(address: address) }
    }
    .onChange(of: store.activeID) { _, _ in syncAddress() }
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
        if !store.active.isHome, let url = store.active.url { address = url.absoluteString }
        DispatchQueue.main.async { UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil) }
      } else { syncAddress() }
    }
    .sheet(isPresented: $showingTabs) { tabPicker }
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
        else {
          captureScreenshot(store.active)
          showingTabs = true
        }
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
    .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { value in
      guard !addressFocused, abs(value.translation.width) > 60,
            abs(value.translation.width) > abs(value.translation.height),
            let index = store.tabs.firstIndex(where: { $0.id == store.activeID }) else { return }
      let next = index + (value.translation.width < 0 ? 1 : -1)
      guard store.tabs.indices.contains(next) else { return }
      captureScreenshot(store.active)
      store.activeID = store.tabs[next].id
    })
  }

  private var siteMenu: some View {
    Menu {
      Button(L.t("dapp_browser.menus.close_tab"), systemImage: "xmark", role: .destructive) { closeTab(store.active) }
      if let url = store.active.url {
        ShareLink(item: url) { Label(L.t("dapp_browser.menus.share"), systemImage: "square.and.arrow.up") }
        if !(url.host == "www.google.com" && url.path == "/search") {
          let isFavorite = store.favorites.contains { $0.url == url.absoluteString }
          Button(L.t(isFavorite ? "dapp_browser.menus.undo_favorite" : "dapp_browser.menus.favorite"), systemImage: isFavorite ? "star.slash" : "star") {
            store.toggleFavorite(BrowserSite(name: store.active.title, url: url.absoluteString, image: store.active.favicon))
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

  private var tabPicker: some View {
    VStack(spacing: 0) {
      ScrollView {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 20) {
          ForEach(store.tabs) { tab in
            VStack(alignment: .leading, spacing: 8) {
              HStack(spacing: 8) {
                if let favicon = tab.favicon, let url = URL(string: favicon) {
                  AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    .frame(width: 20, height: 20).clipShape(RoundedRectangle(cornerRadius: 5))
                }
                RText(tab.isHome ? L.t("dapp_browser.menus.home") : (tab.title.isEmpty ? tab.url?.host ?? "" : tab.title), .caption13, weight: .bold, numberOfLines: 1)
                Spacer(minLength: 0)
                Button { closeTab(tab) } label: {
                  RText("􀆄", RainbowType(size: 28, lineHeight: 32, tracking: 0, weight: .bold), token: .labelTertiary, align: .center).frame(width: 32, height: 32)
                }.accessibilityLabel(L.t("dapp_browser.menus.close_tab"))
              }
              Button {
                store.activeID = tab.id
                showingTabs = false
              } label: {
                ZStack {
                  RColor.surfacePrimaryElevated
                  if let screenshot = tab.screenshot, !tab.isHome {
                    Image(uiImage: screenshot).resizable().scaledToFill()
                  } else if tab.isHome {
                    Image(systemName: "house.fill").foregroundStyle(RColor.labelTertiary)
                  }
                }
                .frame(height: 220)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
              }
              .buttonStyle(.pressAnimation(scaleTo: 0.95))
              .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.width < -80 || value.predictedEndTranslation.width < -140 {
                  closeTab(tab)
                }
              })
            }
          }
        }.padding(16)
      }
      HStack {
        iconButton(L.t("dapp_browser.menus.new_tab"), image: "􀅼") { store.newTab(); showingTabs = false }
        Spacer()
        Button(L.t("button.done")) { showingTabs = false }
          .font(.custom(RainbowWeight.heavy.rawValue, size: 20))
          .padding(.horizontal, 20).frame(height: 44)
          .background(RColor.fillSecondary, in: Capsule())
      }.padding(16)
    }
    .background(RColor.surfacePrimary.ignoresSafeArea())
  }

  private var savedSession: SavedBrowserSession {
    SavedBrowserSession(
      tabs: store.tabs.map { SavedBrowserTab(url: $0.url?.absoluteString, isHome: $0.isHome,
        screenshot: screenshotPaths[$0.id], title: $0.title, favicon: $0.favicon,
        screenshotURL: screenshotURLs[$0.id]) },
      activeIndex: store.tabs.firstIndex(where: { $0.id == store.activeID }) ?? 0
    )
  }

  private func openRequestedURL() {
    guard BrowserSession.restored, let requestedURL = store.requestedURL else { return }
    store.requestedURL = nil
    var components = URLComponents(url: requestedURL, resolvingAgainstBaseURL: false)
    let referral: (String, String)?
    switch requestedURL.host?.lowercased() {
    case "polymarket.com", "www.polymarket.com": referral = ("r", "rnbw")
    case "app.lighter.xyz", "lighter.xyz", "www.lighter.xyz": referral = ("referral", "7228476M")
    default: referral = nil
    }
    if let referral, !(components?.queryItems ?? []).contains(where: { $0.name == referral.0 }) {
      let queryItems = components?.queryItems ?? []
      components?.queryItems = queryItems + [URLQueryItem(name: referral.0, value: referral.1)]
    }
    store.newTab()
    store.open((components?.url ?? requestedURL).absoluteString)
  }

  private func restoreTabs() {
    guard !BrowserSession.restored else { return }
    defer { BrowserSession.restored = true }
    guard let data = UserDefaults.standard.data(forKey: BrowserSession.key),
          let session = try? JSONDecoder().decode(SavedBrowserSession.self, from: data),
          !session.tabs.isEmpty else { return }
    for (index, saved) in session.tabs.enumerated() {
      if index > 0 { store.newTab() }
      if !saved.isHome, let url = saved.url { store.open(url) }
      let tab = store.active
      tab.title = saved.title ?? ""
      tab.favicon = saved.favicon
      if let name = saved.screenshot, saved.screenshotURL == saved.url {
        let file = Self.screenshotDirectory.appendingPathComponent(name)
        tab.screenshot = UIImage(contentsOfFile: file.path)
        if tab.screenshot != nil {
          screenshotPaths[tab.id] = name
          screenshotURLs[tab.id] = saved.screenshotURL
        }
      }
    }
    store.activeID = store.tabs[min(max(session.activeIndex, 0), store.tabs.count - 1)].id
    syncAddress()
  }

  private static var screenshotDirectory: URL {
    FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("BrowserScreenshots", isDirectory: true)
  }

  private func captureScreenshot(_ tab: BrowserTab) {
    guard !tab.isHome, let url = tab.url?.absoluteString else { return }
    tab.webView.takeSnapshot(with: nil) { image, _ in
      guard let image, tab.url?.absoluteString == url, !tab.isHome,
            store.tabs.contains(where: { $0.id == tab.id }),
            let data = image.jpegData(compressionQuality: 0.8) else { return }
      do {
        try FileManager.default.createDirectory(at: Self.screenshotDirectory, withIntermediateDirectories: true)
        let name = screenshotPaths[tab.id] ?? "screenshot-\(UUID().uuidString).jpg"
        try data.write(to: Self.screenshotDirectory.appendingPathComponent(name), options: .atomic)
        tab.screenshot = image
        screenshotPaths[tab.id] = name
        screenshotURLs[tab.id] = url
      } catch {
        tab.screenshot = image
      }
    }
  }

  private func closeTab(_ tab: BrowserTab) {
    if let name = screenshotPaths.removeValue(forKey: tab.id) {
      try? FileManager.default.removeItem(at: Self.screenshotDirectory.appendingPathComponent(name))
    }
    screenshotURLs.removeValue(forKey: tab.id)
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
