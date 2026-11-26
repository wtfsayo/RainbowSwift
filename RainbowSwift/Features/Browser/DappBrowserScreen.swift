// Port of src/features/dapp-browser/screens/DappBrowser.tsx
// Homepage controls: components/search-input/AccountIcon.tsx:48-60,
// SearchInput.tsx:411-457, TabButton.tsx:26-26,53-59; constants/Dimensions.ts:7-10.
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

  var body: some View {
    VStack(spacing: 0) {
      ZStack {
        if store.active.isHome {
          BrowserHomepage(store: store)
        } else {
          BrowserWebView(tab: store.active, store: store)
            .id(store.active.id)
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
      .overlay(alignment: .top) {
        if store.active.isLoading {
          GeometryReader { geo in
            Rectangle().fill(Color.blue50).frame(width: geo.size.width * store.active.progress, height: 2)
          }.frame(height: 2)
        }
      }
      toolbar
    }
    .background(browserBackground.ignoresSafeArea())
    .onAppear {
      DappProvider.shared.updateAccount(app.account)
      restoreTabs()
    }
    .onChange(of: app.account) { _, account in DappProvider.shared.updateAccount(account) }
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
      if focused, !store.active.isHome, let url = store.active.url { address = url.absoluteString }
      else if !focused { syncAddress() }
    }
    .sheet(isPresented: $showingTabs) { tabPicker }
    .sheet(isPresented: $showingControlPanel) {
      DappControlPanel(origin: store.active.isHome ? nil : store.active.url)
    }
    .sheet(item: Binding(get: { store.requestQueue.current }, set: { _ in })) { request in
      DappRequestSheet(request: request, queue: store.requestQueue)
        .id(request.id)
        .interactiveDismissDisabled()
    }
  }

  @ViewBuilder private var toolbar: some View {
    if store.active.isHome {
      homepageToolbar
    } else {
      navigationToolbar
    }
  }

  private var homepageToolbar: some View {
    HStack(spacing: 12) {
      if let account = app.account {
        Button { showingControlPanel = true } label: {
          ZStack {
            if let url = account.avatarURL {
              AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
              } placeholder: {
                browserBackground
              }
            } else {
              Circle().fill(account.accentColor)
              Text(account.emoji).font(.system(size: 22))
            }
          }
          .frame(width: 44, height: 44)
          .clipShape(Circle())
        }
        .accessibilityLabel("Account and site controls")
        .buttonStyle(.pressAnimation(scaleTo: 0.8))
      }
      TextField(L.t("dapp_browser.address_bar.input_placeholder"), text: $address)
        .font(.custom(RainbowWeight.bold.rawValue, size: 17))
        .multilineTextAlignment(.center)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .keyboardType(.webSearch)
        .focused($addressFocused)
        .onSubmit {
          store.open(store.search(address).first?.url ?? address)
          addressFocused = false
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .background {
          RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RColor.fillSecondary))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.08 : 0), lineWidth: 1))
        }
        .accessibilityLabel(L.t("dapp_browser.address_bar.input_placeholder"))
        .accessibilityIdentifier("browser-search-input")
      Button {
        captureScreenshot(store.active)
        showingTabs = true
      } label: {
        Image(systemName: "square.on.square")
          .font(.system(size: 19, weight: .bold))
          .foregroundStyle(RColor.label)
          .frame(width: 44, height: 44)
          .background {
            Circle()
              .fill(.ultraThinMaterial)
              .overlay(Circle().fill(RColor.fillSecondary))
              .overlay(Circle().strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.08 : 0), lineWidth: 1))
          }
      }
      .accessibilityLabel("Tabs")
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

  private var navigationToolbar: some View {
    VStack(spacing: 2) {
      HStack(spacing: 0) {
        if let account = app.account, !addressFocused {
          Button { showingControlPanel = true } label: {
            Text(account.emoji).font(.system(size: 22))
              .frame(width: 40, height: 40).background(account.accentColor, in: Circle())
              .frame(width: 48, height: 48)
          }
          .accessibilityLabel("Account and site controls")
          .buttonStyle(.pressAnimation(scaleTo: 0.8))
        }
        iconButton(L.t("dapp_browser.menus.back"), image: "chevron.left", disabled: !store.active.canGoBack || store.active.isHome) {
          store.active.webView.goBack()
        }
        iconButton(L.t("dapp_browser.menus.forward"), image: "chevron.right", disabled: !store.active.canGoForward || store.active.isHome) {
          store.active.webView.goForward()
        }
        TextField(L.t("dapp_browser.address_bar.input_placeholder"), text: $address)
          .font(.custom(RainbowWeight.semibold.rawValue, size: 20))
          .tracking(0.36)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .keyboardType(.webSearch)
          .focused($addressFocused)
          .onSubmit {
            store.open(store.search(address).first?.url ?? address)
            addressFocused = false
          }
          .padding(.horizontal, 16)
          .frame(height: 48)
          .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RColor.fillSecondary))
          .accessibilityLabel(L.t("dapp_browser.address_bar.input_placeholder"))
          .accessibilityIdentifier("browser-search-input")
        iconButton("Tabs", image: "square.on.square") {
          captureScreenshot(store.active)
          showingTabs = true
        }
      }
      HStack(spacing: 0) {
        iconButton(L.t("dapp_browser.menus.home"), image: "house") {
          store.active.isHome = true
          store.active.webView.stopLoading()
          address = ""
          addressFocused = false
        }
        Spacer()
        if !store.active.isHome, let url = store.active.url {
          iconButton("Site controls", image: "slider.horizontal.3") { showingControlPanel = true }
          iconButton(L.t("dapp_browser.menus.favorite"), image: store.favorites.contains(where: { $0.url == url.absoluteString }) ? "star.fill" : "star") {
            store.toggleFavorite(BrowserSite(name: store.active.title.isEmpty ? (url.host ?? url.absoluteString) : store.active.title, url: url.absoluteString, image: store.active.favicon))
          }
        }
        iconButton(store.active.isLoading ? "Stop" : "Reload", image: store.active.isLoading ? "xmark" : "arrow.clockwise", disabled: store.active.isHome) {
          if store.active.isLoading { store.active.webView.stopLoading() }
          else { store.active.webView.reload() }
        }
        iconButton(L.t("dapp_browser.menus.new_tab"), image: "plus") { store.newTab() }
      }
      .frame(height: 36)
    }
    .padding(.horizontal, 8)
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

  private func iconButton(_ label: String, image: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: image)
        .font(.system(size: 17, weight: .semibold))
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
    return ScrollView {
      if query.isEmpty {
        VStack(spacing: 24) {
          Image(systemName: "magnifyingglass").font(.system(size: 34, weight: .heavy))
          RText(L.t("dapp_browser.search.find_apps_and_more"), .body17, weight: .heavy, token: .labelQuaternary)
        }
        .foregroundStyle(RColor.labelQuaternary)
        .frame(maxWidth: .infinity, minHeight: 300)
        .onTapGesture { addressFocused = false }
      } else {
        VStack(alignment: .leading, spacing: 12) {
          if let first = results.first { searchRow(first, highlighted: true) }
          if !results.isEmpty {
            RText(L.t("dapp_browser.search.more_results"), .title20, weight: .heavy).padding(.top, 20)
          }
          Button {
            var components = URLComponents(string: "https://www.google.com/search")!
            components.queryItems = [URLQueryItem(name: "q", value: query)]
            if let url = components.url { store.open(url.absoluteString); addressFocused = false }
          } label: {
            searchRowContent(name: "\(L.t("dapp_browser.search.search")) \"\(query)\"", detail: "Google", image: nil)
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.95))
          ForEach(Array(results.dropFirst())) { site in searchRow(site, highlighted: false) }
        }
        .padding(.horizontal, 24)
        .padding(.top, 42)
      }
    }
    .background(browserBackground)
  }

  private func searchRow(_ site: BrowserSite, highlighted: Bool) -> some View {
    Button {
      store.open(site.url)
      addressFocused = false
    } label: {
      if highlighted {
        searchRowContent(name: site.name, detail: URL(string: site.url)?.host ?? site.url, image: site.image)
          .rainbowBackground(.fill, in: RoundedRectangle(cornerRadius: 18))
      } else {
        searchRowContent(name: site.name, detail: URL(string: site.url)?.host ?? site.url, image: site.image)
      }
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.95))
  }

  private func searchRowContent(name: String, detail: String, image: String?) -> some View {
    HStack(spacing: 12) {
      ZStack {
        RColor.fill
        if let image, let url = URL(string: image) {
          AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
        } else {
          Image(systemName: "globe").foregroundStyle(RColor.labelQuaternary)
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
                  Image(systemName: "xmark.circle.fill").frame(width: 32, height: 32)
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
        iconButton(L.t("dapp_browser.menus.new_tab"), image: "plus") { store.newTab(); showingTabs = false }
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
