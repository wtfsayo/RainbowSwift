// Port of src/features/sandbox/data/stores/sandboxDiagnosticsStore.ts
import Foundation
import Observation
import WebKit

@MainActor @Observable
final class SandboxDiagnosticsStore {
  static let shared = SandboxDiagnosticsStore()

  enum Status: String { case idle, running, pass, fail }
  struct Case {
    var status: Status = .idle
    var detail: String?
    var run = UUID()
  }

  var isOpen = false
  private(set) var cases = Dictionary(uniqueKeysWithValues: SandboxCaseID.allCases.map { ($0, Case()) })
  private var probes: [SandboxCaseID: SandboxWebViewProbe] = [:]
  private var httpTasks: [SandboxCaseID: URLSessionDataTask] = [:]
  private var timeouts: [SandboxCaseID: Task<Void, Never>] = [:]

  func open() { isOpen = true }
  func close() {
    probes.values.forEach { $0.stop() }
    probes.removeAll()
    httpTasks.values.forEach { $0.cancel() }
    httpTasks.removeAll()
    timeouts.values.forEach { $0.cancel() }
    timeouts.removeAll()
    isOpen = false
    cases = Dictionary(uniqueKeysWithValues: SandboxCaseID.allCases.map { ($0, Case()) })
  }

  func runAll() { SandboxCaseID.allCases.forEach(runCase) }

  func runCase(_ id: SandboxCaseID) {
    guard cases[id]?.status != .running else { return }
    let run = UUID()
    cases[id] = Case(status: .running, detail: nil, run: run)
    switch id {
    case .httpAllowed, .httpBlocked:
      let url = id == .httpAllowed ? SandboxHosts.allowed : SandboxHosts.blocked
      let task = URLSession.shared.dataTask(with: url) { _, response, error in
        let result: SandboxResult
        if id == .httpAllowed {
          if let error { result = SandboxClassifier.httpAllowed(.error(error.localizedDescription)) }
          else if let response = response as? HTTPURLResponse {
            result = SandboxClassifier.httpAllowed(.response(ok: (200..<300).contains(response.statusCode), status: response.statusCode))
          } else { result = SandboxClassifier.httpAllowed(.error("Invalid response")) }
        } else if let error {
          result = SandboxClassifier.httpBlocked(.rejected(error.localizedDescription))
        } else if let response = response as? HTTPURLResponse {
          result = SandboxClassifier.httpBlocked(.resolved(response.statusCode))
        } else { result = SandboxClassifier.httpBlocked(.rejected("Invalid response")) }
        Task { @MainActor in self.record(id, run: run, result: result) }
      }
      httpTasks[id] = task
      task.resume()
      if id == .httpBlocked {
        // RN httpProbes.ts:7,28 classifies an unanswered blocked request after four seconds.
        timeouts[id] = Task { @MainActor in
          do { try await Task.sleep(for: .seconds(4)) } catch { return }
          self.record(id, run: run, result: SandboxClassifier.httpBlocked(.timeout))
        }
      }
    case .webviewAllowed, .webviewBlocked:
      let probe = SandboxWebViewProbe(id: id) { [weak self] result in
        self?.record(id, run: run, result: result)
      }
      probes[id] = probe
      probe.start()
    }
  }

  func record(_ id: SandboxCaseID, run: UUID, result: SandboxResult) {
    guard let current = cases[id], current.status == .running, current.run == run else { return }
    timeouts.removeValue(forKey: id)?.cancel()
    httpTasks.removeValue(forKey: id)?.cancel()
    probes.removeValue(forKey: id)?.stop()
    cases[id]?.status = result.passed ? .pass : .fail
    cases[id]?.detail = result.detail
  }
}

@MainActor
private final class SandboxWebViewProbe: NSObject, WKNavigationDelegate {
  private let id: SandboxCaseID
  private let finish: (SandboxResult) -> Void
  private let webView = WKWebView()
  private var timeout: Task<Void, Never>?

  init(id: SandboxCaseID, finish: @escaping (SandboxResult) -> Void) {
    self.id = id
    self.finish = finish
  }

  func start() {
    webView.navigationDelegate = self
    webView.load(URLRequest(url: id == .webviewAllowed ? SandboxHosts.allowed : SandboxHosts.blocked))
    // RN WebViewAllowedProbe.tsx:11,22 and WebViewBlockedProbe.tsx:12,34 set probe timeouts.
    timeout = Task { @MainActor in
      do { try await Task.sleep(for: .seconds(id == .webviewAllowed ? 12 : 8)) } catch { return }
      finish(id == .webviewAllowed ? SandboxClassifier.webViewAllowed(false) : SandboxClassifier.webViewBlocked(false))
    }
  }

  func stop() {
    timeout?.cancel()
    webView.stopLoading()
    webView.navigationDelegate = nil
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    if id == .webviewAllowed {
      finish(SandboxClassifier.webViewAllowed(true))
    } else if let url = webView.url, url.absoluteString.contains(SandboxHosts.blockedHost) {
      // RN WebViewBlockedProbe.tsx:13-16 waits for a possible block error.
      timeout?.cancel()
      timeout = Task { @MainActor in
        do { try await Task.sleep(for: .milliseconds(1500)) } catch { return }
        finish(SandboxClassifier.webViewBlocked(true, url: url.absoluteString))
      }
    }
  }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed() }
  func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed() }
  private func failed() {
    finish(id == .webviewAllowed ? SandboxClassifier.webViewAllowed(false) : SandboxClassifier.webViewBlocked(false))
  }
}
