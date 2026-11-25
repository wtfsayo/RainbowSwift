// Port of src/features/dapp-browser/components/BrowserTab.tsx
// BrowserTab -> WKWebView (one instance per tab; dark background)
//            -> navigation state, progress, title, recents, error
import SwiftUI
import WebKit

struct BrowserWebView: UIViewRepresentable {
  let tab: BrowserTab
  let store: BrowserStore

  func makeCoordinator() -> Coordinator { Coordinator(tab: tab, store: store) }

  func makeUIView(context: Context) -> WKWebView {
    let webView = tab.webView
    webView.isOpaque = false
    webView.backgroundColor = .black
    webView.scrollView.backgroundColor = .black
    webView.navigationDelegate = context.coordinator
    webView.uiDelegate = context.coordinator
    context.coordinator.observe(webView)
    return webView
  }

  func updateUIView(_ webView: WKWebView, context: Context) {}

  final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
    let tab: BrowserTab
    let store: BrowserStore
    private var observations: [NSKeyValueObservation] = []

    init(tab: BrowserTab, store: BrowserStore) {
      self.tab = tab
      self.store = store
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
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
      tab.url = webView.url
      tab.title = webView.title ?? ""
      if let url = webView.url { store.record(url: url, title: webView.title) }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
      if (error as NSError).code != NSURLErrorCancelled { tab.error = error.localizedDescription }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
      if (error as NSError).code != NSURLErrorCancelled { tab.error = error.localizedDescription }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
      if navigationAction.targetFrame == nil, let url = navigationAction.request.url { webView.load(URLRequest(url: url)) }
      return nil
    }
  }
}
