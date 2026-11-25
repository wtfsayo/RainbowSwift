// Port of src/screens/LearnWebViewScreen.tsx
// SlackSheet: surfacePrimaryElevated, full height, no top padding
// |- header height 60: centered Learn 20 heavy, share at right 20
// `- WebView: theme-aware article CSS, loading activity indicator, touch disabled
import SwiftUI
import WebKit

struct LearnWebViewScreen: View {
  let url: URL
  @Environment(\.colorScheme) private var colorScheme
  @State private var store = BrowserStore()

  var body: some View {
    VStack(spacing: 0) {
      ZStack {
        RText(L.t("cards.learn.learn"), .title20, weight: .heavy)
        HStack {
          Spacer()
          ShareLink(item: url) {
            Image(systemName: "square.and.arrow.up")
              .font(.system(size: 20, weight: .bold)).foregroundStyle(RColor.label)
              .frame(width: 44, height: 44)
          }.buttonStyle(.pressAnimation())
        }.padding(.trailing, 20)
      }.frame(height: 60)
      ZStack {
        BrowserWebView(tab: store.active, store: store).allowsHitTesting(false)
        if store.active.isLoading { ProgressView().tint(RColor.label) }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .background(RColor.surfacePrimaryElevated)
    .onAppear {
      guard store.active.url == nil else { return }
      let css = """
      .super-navbar.simple, .notion-header__icon-wrapper, .intercom-lightweight-app { display: none; }
      body { background-color: #FFFFFF; }
      @media (prefers-color-scheme: dark) {
        body { background-color: #12131A; }
        h1, h2, h3, h4, h5, p, li, .notion-callout__content { color: white; }
        .bg-gray-light { background-color: rgba(245,248,255,0.16); }
        .notion-callout.bg-gray-light.border { border-color: rgba(245,248,255,0.16); }
      }
      """
      let escaped = css.replacingOccurrences(of: "\n", with: " ")
      let script = "var style = document.createElement('style'); style.textContent = '\(escaped)'; document.head.appendChild(style);"
      store.active.webView.configuration.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
      openArticle()
    }
    .onChange(of: colorScheme) { _, _ in openArticle() }
  }

  private func openArticle() {
    var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
    let existingQuery = components?.queryItems ?? []
    components?.queryItems = existingQuery + [
      URLQueryItem(name: "utm_medium", value: "referral"),
      URLQueryItem(name: "utm_source", value: "rainbow-app"),
      URLQueryItem(name: "campaign", value: "card"),
      URLQueryItem(name: "isDarkMode", value: colorScheme == .dark ? "true" : "false"),
    ]
    store.open((components?.url ?? url).absoluteString)
  }
}
