// Port of src/features/dapp-browser/components/BrowserTab.tsx
// BrowserTab -> WKWebView (one instance per tab; dark background)
//            -> navigation state, progress, title, recents, error
import SwiftUI
import WebKit

struct BrowserWebView: UIViewRepresentable {
  let tab: BrowserTab
  let store: BrowserStore
  var onWalletConnectRedirect: (() -> Void)? = nil
  // RNCWebViewImpl.m:1469–1483 clears opacity only during provisional navigation.

  func makeCoordinator() -> Coordinator { Coordinator(tab: tab, store: store, onWalletConnectRedirect: onWalletConnectRedirect) }

  func makeUIView(context: Context) -> WKWebView {
    let webView = tab.webView
    webView.isOpaque = webView.url != nil && !webView.isLoading
    webView.backgroundColor = webView.isOpaque ? webView.underPageBackgroundColor : .clear
    webView.scrollView.backgroundColor = .clear
    webView.allowsBackForwardNavigationGestures = true
    webView.navigationDelegate = context.coordinator
    webView.uiDelegate = context.coordinator
    context.coordinator.observe(webView)
    return webView
  }

  func updateUIView(_ webView: WKWebView, context: Context) {}

  final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
    let tab: BrowserTab
    let store: BrowserStore
    let onWalletConnectRedirect: (() -> Void)?
    private var observations: [NSKeyValueObservation] = []

    init(tab: BrowserTab, store: BrowserStore, onWalletConnectRedirect: (() -> Void)?) {
      self.tab = tab
      self.store = store
      self.onWalletConnectRedirect = onWalletConnectRedirect
    }

    func observe(_ webView: WKWebView) {
      observations = [
        webView.observe(\.canGoBack, options: [.initial, .new]) { [weak self] view, _ in
          DispatchQueue.main.async { self?.tab.canGoBack = view.canGoBack }
        },
        webView.observe(\.canGoForward, options: [.initial, .new]) { [weak self] view, _ in
          DispatchQueue.main.async { self?.tab.canGoForward = view.canGoForward }
        },
        webView.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] view, _ in
          DispatchQueue.main.async { self?.tab.progress = view.estimatedProgress }
        },
        webView.observe(\.isLoading, options: [.initial, .new]) { [weak self] view, _ in
          DispatchQueue.main.async { self?.tab.isLoading = view.isLoading }
        },
      ]
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
      tab.error = nil
      tab.title = ""
      webView.backgroundColor = .clear
      webView.isOpaque = false
      webView.underPageBackgroundColor = nil
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
      tab.url = webView.url
      webView.isOpaque = true
      // useWebViewHandlers.ts:78–83 uses WebKit's own under-page color, not the wallet theme.
      webView.backgroundColor = webView.underPageBackgroundColor
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
      tab.url = webView.url
      tab.title = webView.title ?? ""
      guard let url = webView.url else { return }
      webView.evaluateJavaScript("""
        (() => {
          const icons = [...document.querySelectorAll("link[rel='apple-touch-icon'], link[rel='shortcut icon'], link[rel='icon']")];
          let best = null, bestSize = -1;
          for (const icon of icons) {
            const size = icon.type === 'image/svg+xml' ? 1000 :
              icon.sizes.length ? Math.max(...[...icon.sizes].map(s => parseInt(s, 10) || 0)) :
              icon.rel === 'apple-touch-icon' ? 180 : 0;
            if (size > bestSize) { best = icon.href; bestSize = size; }
            if (size >= 180) break;
          }
          return best;
        })()
        """) { [weak self, weak webView] result, _ in
        guard let self, let webView, webView.url == url else { return }
        let image = result as? String
        self.tab.favicon = image
        self.store.updateMetadata(url: url, title: webView.title, image: image)
      }
      webView.takeSnapshot(with: nil) { [weak self, weak webView] image, _ in
        guard webView?.url == url else { return }
        self?.tab.screenshot = image
      }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
      if (error as NSError).code != NSURLErrorCancelled { tab.error = error.localizedDescription }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
      if (error as NSError).code != NSURLErrorCancelled { tab.error = error.localizedDescription }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
      if let url = tab.url { webView.load(URLRequest(url: url)) }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
      guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased() else {
        decisionHandler(.allow)
        return
      }
      if let onWalletConnectRedirect,
         url.absoluteString.hasPrefix("rainbow://wc") || url.absoluteString.hasPrefix("https://rnbwappdotcom.app.link/") {
        decisionHandler(.cancel)
        onWalletConnectRedirect()
        webView.reload()
        return
      }
      if url.host?.lowercased() == "apps.apple.com", navigationAction.navigationType == .linkActivated {
        decisionHandler(.cancel)
        UIApplication.shared.open(url)
      } else if ["http", "https", "about", "blob", "data"].contains(scheme) {
        decisionHandler(.allow)
      } else {
        decisionHandler(.cancel)
        if navigationAction.navigationType == .linkActivated {
          UIApplication.shared.open(url)
        }
      }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
      if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
        if let onWalletConnectRedirect,
           url.absoluteString.hasPrefix("rainbow://wc") || url.absoluteString.hasPrefix("https://rnbwappdotcom.app.link/") {
          onWalletConnectRedirect()
          webView.reload()
          return nil
        }
        if ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host?.lowercased() != "apps.apple.com" {
          store.newTab()
          store.open(url.absoluteString)
        } else if navigationAction.navigationType == .linkActivated {
          UIApplication.shared.open(url)
        }
      }
      return nil
    }
  }
}
