// Port of src/features/dapp-browser/screens/DappBrowser.tsx
// Page: black #000000
// |- BrowserTab: Homepage or WKWebView, progress indicator
// `- Search: bottom bar 88; address input height 48, radius 18; tab controls
import SwiftUI

struct DappBrowserScreen: View {
  @Environment(AppModel.self) private var app
  @State private var store = BrowserStore()
  @State private var address = ""
  @State private var showingTabs = false
  @State private var showingControlPanel = false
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
              RText("Something went wrong", .title20, weight: .heavy)
              RText(error, .sub15, color: RColor.labelSecondary, align: .center)
              Button("Reload") { store.active.webView.reload() }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
          }
        }
      }
      .overlay(alignment: .top) {
        if store.active.isLoading {
          GeometryReader { geo in
            Rectangle().fill(Color.blue50).frame(width: geo.size.width * store.active.progress, height: 2)
          }.frame(height: 2)
        }
      }
      toolbar
    }
    .background(Color.black.ignoresSafeArea())
    .onAppear { DappProvider.shared.updateAccount(app.account) }
    .onChange(of: app.account) { _, account in DappProvider.shared.updateAccount(account) }
    .task { await store.fetchTrending() }
    .onChange(of: store.activeID) { _, _ in syncAddress() }
    .onChange(of: store.active.url) { _, _ in if !addressFocused { syncAddress() } }
    .onChange(of: addressFocused) { _, focused in
      if focused, !store.active.isHome, let url = store.active.url { address = url.absoluteString }
      else if !focused { syncAddress() }
    }
    .sheet(isPresented: $showingTabs) { tabPicker }
    .sheet(isPresented: $showingControlPanel) {
      if let origin = store.active.url { DappControlPanel(origin: origin) }
    }
    .sheet(item: Binding(get: { store.requestQueue.current }, set: { _ in })) { request in
      DappRequestSheet(request: request, queue: store.requestQueue)
        .id(request.id)
        .interactiveDismissDisabled()
    }
  }

  private var toolbar: some View {
    VStack(spacing: 2) {
      HStack(spacing: 0) {
        iconButton("Back", image: "chevron.left", disabled: !store.active.canGoBack || store.active.isHome) {
          store.active.webView.goBack()
        }
        iconButton("Forward", image: "chevron.right", disabled: !store.active.canGoForward || store.active.isHome) {
          store.active.webView.goForward()
        }
        TextField("Search or enter website", text: $address)
          .font(.custom(RainbowWeight.semibold.rawValue, size: 20))
          .tracking(0.36)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .keyboardType(.webSearch)
          .submitLabel(.go)
          .focused($addressFocused)
          .onSubmit {
            store.open(address)
            addressFocused = false
          }
          .padding(.horizontal, 16)
          .frame(height: 48)
          .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white20))
          .accessibilityLabel("Search or enter website")
        iconButton("Tabs", image: "square.on.square") { showingTabs = true }
      }
      HStack(spacing: 0) {
        iconButton("Home", image: "house") {
          store.active.isHome = true
          store.active.webView.stopLoading()
          address = ""
          addressFocused = false
        }
        Spacer()
        if !store.active.isHome, let url = store.active.url {
          iconButton("Site controls", image: "slider.horizontal.3") { showingControlPanel = true }
          iconButton("Favorite", image: store.favorites.contains(where: { $0.url == url.absoluteString }) ? "star.fill" : "star") {
            store.toggleFavorite(BrowserSite(name: store.active.title.isEmpty ? (url.host ?? url.absoluteString) : store.active.title, url: url.absoluteString, image: nil))
          }
        }
        iconButton(store.active.isLoading ? "Stop" : "Reload", image: store.active.isLoading ? "xmark" : "arrow.clockwise", disabled: store.active.isHome) {
          if store.active.isLoading { store.active.webView.stopLoading() }
          else { store.active.webView.reload() }
        }
        iconButton("New Tab", image: "plus") { store.newTab() }
      }
      .frame(height: 36)
    }
    .padding(.horizontal, 8)
    .frame(height: 88)
    .background(Color.black)
  }

  private func iconButton(_ label: String, image: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: image)
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(.white.opacity(disabled ? 0.3 : 0.8))
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
    .disabled(disabled)
    .accessibilityLabel(label)
    .buttonStyle(.pressAnimation(scaleTo: 0.86))
  }

  private var tabPicker: some View {
    NavigationStack {
      List {
        ForEach(store.tabs) { tab in
          HStack {
            Button {
              store.activeID = tab.id
              showingTabs = false
            } label: {
              HStack {
                Text(tab.isHome ? "Home" : (tab.title.isEmpty ? tab.url?.host ?? "" : tab.title))
                Spacer()
                if tab.id == store.activeID { Image(systemName: "checkmark") }
              }
              .contentShape(Rectangle())
            }
            Button(role: .destructive) { store.closeTab(tab.id) } label: { Image(systemName: "xmark.circle.fill") }
              .buttonStyle(.borderless)
              .accessibilityLabel("Close Tab")
          }
        }
      }
      .navigationTitle("Tabs")
      .toolbar {
        ToolbarItem(placement: .topBarLeading) { Button("New Tab") { store.newTab(); showingTabs = false } }
        ToolbarItem(placement: .topBarTrailing) { Button("Done") { showingTabs = false } }
      }
    }
    .preferredColorScheme(.dark)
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
