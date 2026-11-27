// Port of src/features/sandbox/ui/components/SandboxDiagnosticsOverlay.tsx
// Overlay -> card -> title, scrollable case rows, Run all / Close buttons
//         -> non-interactive WebView probes while their cases are running
import SwiftUI
import WebKit

struct SandboxDiagnosticsOverlay: View {
  @State private var store = SandboxDiagnosticsStore.shared
  @State private var rowsHeight: CGFloat = 0

  static var isAvailable: Bool {
    if AppEnvironment.isTest { return true }
    #if targetEnvironment(simulator)
    return true
    #else
    if Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil { return true }
    return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
    #endif
  }

  var body: some View {
    if store.isOpen {
      GeometryReader { geometry in
        ZStack {
          Color.black.opacity(0.4).ignoresSafeArea()
          VStack(alignment: .leading, spacing: 0) {
            RText("Sandbox diagnostics", .title20, weight: .bold)
            ScrollView {
              VStack(spacing: 0) {
                ForEach(SandboxCaseID.allCases) { id in
                  SandboxCaseRow(id: id, store: store)
                  if id != SandboxCaseID.allCases.last { RColor.separatorTertiary.frame(height: 1) }
                }
              }
              .fixedSize(horizontal: false, vertical: true)
              .background {
                GeometryReader { proxy in
                  Color.clear.preference(key: SandboxRowsHeightKey.self, value: proxy.size.height)
                }
              }
            }
            .frame(height: min(rowsHeight, max(0, geometry.size.height * 0.8 - 130)))
            .onPreferenceChange(SandboxRowsHeightKey.self) { rowsHeight = $0 }
            .padding(.top, 12)
            HStack(spacing: 12) {
              Button { store.runAll() } label: {
                RText("Run all", .sub15, weight: .semibold, token: .white)
                  .frame(maxWidth: .infinity).padding(.vertical, 12)
                  .rainbowBackground(.accent, in: RoundedRectangle(cornerRadius: 10))
              }.accessibilityIdentifier("sandbox-run-all")
              Button { store.close() } label: {
                RText("Close", .sub15, weight: .semibold)
                  .frame(maxWidth: .infinity).padding(.vertical, 12)
                  .rainbowBackground(.fillSecondary, in: RoundedRectangle(cornerRadius: 10))
              }.accessibilityIdentifier("sandbox-close")
            }.buttonStyle(.plain).padding(.top, 16)
          }
          .padding(20)
          .frame(maxHeight: geometry.size.height * 0.8)
          .rainbowBackground(.surfacePrimary, in: RoundedRectangle(cornerRadius: 16))
          .padding(.horizontal, 20)
          VStack {
            Spacer()
            HStack(spacing: 0) {
              ForEach([SandboxCaseID.webviewAllowed, .webviewBlocked]) { id in
                if let item = store.cases[id], item.status == .running {
                  SandboxWebViewProbe(id: id, run: item.run, store: store)
                    .id(item.run)
                    .frame(maxWidth: .infinity)
                }
              }
            }.frame(height: 100).allowsHitTesting(false).accessibilityHidden(true)
          }
        }
      }.ignoresSafeArea()
    }
  }
}

private struct SandboxRowsHeightKey: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct SandboxCaseRow: View {
  let id: SandboxCaseID
  let store: SandboxDiagnosticsStore

  private var label: String {
    switch id {
    case .httpAllowed: return "HTTP: allowed host reachable"
    case .httpBlocked: return "HTTP: blocked host unreachable"
    case .webviewAllowed: return "WebView: allowed page loads"
    case .webviewBlocked: return "WebView: blocked navigation prevented"
    }
  }

  var body: some View {
    if let item = store.cases[id] {
      Button { store.runCase(id) } label: {
        HStack {
          VStack(alignment: .leading, spacing: 2) {
            RText(label, .sub15, weight: .medium)
            if let detail = item.detail { RText(detail, .mini11, weight: .regular, token: .labelQuaternary) }
          }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 12)
          RText(item.status.rawValue.uppercased(), .caption13, weight: .bold,
                token: item.status == .pass ? .green : item.status == .fail ? .red : .labelTertiary)
        }.padding(.vertical, 12).contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityIdentifier("sandbox-case-\(id.rawValue)-\(item.status.rawValue)")
    }
  }
}

private struct SandboxWebViewProbe: UIViewRepresentable {
  let id: SandboxCaseID
  let run: UUID
  let store: SandboxDiagnosticsStore

  func makeCoordinator() -> Coordinator { Coordinator(id: id, run: run, store: store) }
  func makeUIView(context: Context) -> WKWebView {
    let webView = WKWebView()
    webView.navigationDelegate = context.coordinator
    webView.load(URLRequest(url: id == .webviewAllowed ? SandboxHosts.allowed : SandboxHosts.blocked))
    context.coordinator.startTimeout()
    return webView
  }
  func updateUIView(_ webView: WKWebView, context: Context) {}
  static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
    coordinator.timeout?.cancel()
    coordinator.breach?.cancel()
    webView.stopLoading()
    webView.navigationDelegate = nil
  }

  final class Coordinator: NSObject, WKNavigationDelegate {
    let id: SandboxCaseID
    let run: UUID
    let store: SandboxDiagnosticsStore
    var timeout: Task<Void, Never>?
    var breach: Task<Void, Never>?
    init(id: SandboxCaseID, run: UUID, store: SandboxDiagnosticsStore) {
      self.id = id; self.run = run; self.store = store
    }
    func startTimeout() {
      timeout = Task { @MainActor in
        do { try await Task.sleep(for: .seconds(id == .webviewAllowed ? 12 : 8)) } catch { return }
        store.record(id, run: run, result: id == .webviewAllowed ? SandboxClassifier.webViewAllowed(false) : SandboxClassifier.webViewBlocked(false))
      }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
      if id == .webviewAllowed {
        store.record(id, run: run, result: SandboxClassifier.webViewAllowed(true))
      } else if let url = webView.url?.absoluteString, url.contains(SandboxHosts.blockedHost) {
        breach?.cancel()
        breach = Task { @MainActor in
          do { try await Task.sleep(for: .milliseconds(1500)) } catch { return }
          store.record(id, run: run, result: SandboxClassifier.webViewBlocked(true, url: url))
        }
      }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed() }
    private func failed() {
      store.record(id, run: run, result: id == .webviewAllowed ? SandboxClassifier.webViewAllowed(false) : SandboxClassifier.webViewBlocked(false))
    }
  }
}
