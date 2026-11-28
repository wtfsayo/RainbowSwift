// Port of src/features/sandbox/core/services/classifier.ts
import Foundation

// Port of src/features/sandbox/core/models/{cases,hosts}.ts and core/services/classifier.ts.
enum SandboxCaseID: String, CaseIterable, Identifiable {
  case httpAllowed = "http_allowed", httpBlocked = "http_blocked"
  case webviewAllowed = "webview_allowed", webviewBlocked = "webview_blocked"
  var id: String { rawValue }
}

enum SandboxHosts {
  static let allowed = URL(string: "https://rainbow.me/")!
  static let blocked = URL(string: "https://example.com/")!
  static let blockedHost = "example.com"
}

struct SandboxResult: Equatable {
  let passed: Bool
  let detail: String
}

enum SandboxClassifier {
  enum HTTPAllowedOutcome { case response(ok: Bool, status: Int), error(String) }
  enum HTTPBlockedOutcome { case resolved(Int), rejected(String), timeout }

  static func httpAllowed(_ outcome: HTTPAllowedOutcome) -> SandboxResult {
    switch outcome {
    case let .response(ok, status):
      return SandboxResult(passed: ok, detail: ok ? "reachable (status \(status))" : "unexpected status \(status)")
    case let .error(error): return SandboxResult(passed: false, detail: "errored: \(error)")
    }
  }

  static func httpBlocked(_ outcome: HTTPBlockedOutcome) -> SandboxResult {
    switch outcome {
    case let .resolved(status):
      return SandboxResult(passed: !(200..<300).contains(status), detail: (200..<300).contains(status) ? "not blocked (status \(status))" : "blocked (status \(status))")
    case .rejected: return SandboxResult(passed: true, detail: "blocked (request failed)")
    case .timeout: return SandboxResult(passed: true, detail: "blocked (no response)")
    }
  }

  static func webViewAllowed(_ loaded: Bool) -> SandboxResult {
    SandboxResult(passed: loaded, detail: loaded ? "allow-listed page loaded" : "allow-listed page did not load")
  }

  static func webViewBlocked(_ reached: Bool, url: String? = nil) -> SandboxResult {
    SandboxResult(passed: !reached, detail: reached ? "loaded blocked host: \(url ?? "")" : "blocked (did not load)")
  }
}
