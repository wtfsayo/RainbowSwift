// Port of src/features/sandbox/data/stores/sandboxDiagnosticsStore.ts
import Foundation
import Observation

// Port of src/features/sandbox/data/stores/sandboxDiagnosticsStore.ts and data/api/httpProbes.ts.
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

  func open() { isOpen = true }
  func close() {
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
      URLSession.shared.dataTask(with: url) { _, response, error in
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
      }.resume()
      if id == .httpBlocked {
        Task { @MainActor in
          try? await Task.sleep(for: .seconds(4))
          self.record(id, run: run, result: SandboxClassifier.httpBlocked(.timeout))
        }
      }
    case .webviewAllowed, .webviewBlocked: break
    }
  }

  func record(_ id: SandboxCaseID, run: UUID, result: SandboxResult) {
    guard let current = cases[id], current.status == .running, current.run == run else { return }
    cases[id]?.status = result.passed ? .pass : .fail
    cases[id]?.detail = result.detail
  }
}
