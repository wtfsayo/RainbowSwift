// Port of src/screens/LearnWebViewScreen.tsx
// SlackSheet: surfacePrimaryElevated, full height, no top padding
// |- header height 60: centered Learn 20 heavy, share at right 20
// `- WebView: theme-aware article CSS, loading activity indicator, native scrolling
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
            RText("􀈂", .title20, weight: .bold, token: .label)
              .frame(width: 44, height: 44)
          }.buttonStyle(.pressAnimation())
        }.padding(.trailing, 20)
      }.frame(height: 60)
      ZStack {
        BrowserWebView(tab: store.active, store: store)
        if store.active.isLoading { ProgressView().tint(RColor.label) }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .background(RColor.surfacePrimaryElevated)
    .onAppear {
      guard store.active.url == nil else { return }
      let css = """
      .super-navbar.simple, .notion-header__icon-wrapper, .intercom-lightweight-app { display: none; }
      body { background-color: \(RColor.shellWebSurfaceLight); }
      @media (prefers-color-scheme: dark) {
        body { background-color: \(RColor.shellWebSurfaceDark); }
        h1, h2, h3, h4, h5, p, li, .notion-callout__content { color: white; }
        .bg-gray-light { background-color: \(RColor.shellWebFillDark); }
        .notion-callout.bg-gray-light.border { border-color: \(RColor.shellWebFillDark); }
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
