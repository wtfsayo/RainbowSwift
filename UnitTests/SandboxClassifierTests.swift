import XCTest
@testable import RainbowSwift

final class SandboxClassifierTests: XCTestCase {
  func testHTTPAllowed() {
    XCTAssertEqual(SandboxClassifier.httpAllowed(.response(ok: true, status: 200)), SandboxResult(passed: true, detail: "reachable (status 200)"))
    XCTAssertEqual(SandboxClassifier.httpAllowed(.response(ok: false, status: 500)), SandboxResult(passed: false, detail: "unexpected status 500"))
    XCTAssertEqual(SandboxClassifier.httpAllowed(.error("network down")), SandboxResult(passed: false, detail: "errored: network down"))
  }

  func testHTTPBlocked() {
    let cases: [(SandboxClassifier.HTTPBlockedOutcome, SandboxResult)] = [
      (.resolved(200), SandboxResult(passed: false, detail: "not blocked (status 200)")),
      (.resolved(299), SandboxResult(passed: false, detail: "not blocked (status 299)")),
      (.resolved(199), SandboxResult(passed: true, detail: "blocked (status 199)")),
      (.resolved(300), SandboxResult(passed: true, detail: "blocked (status 300)")),
      (.resolved(500), SandboxResult(passed: true, detail: "blocked (status 500)")),
      (.rejected("refused"), SandboxResult(passed: true, detail: "blocked (request failed)")),
      (.timeout, SandboxResult(passed: true, detail: "blocked (no response)"))
    ]
    for (outcome, expected) in cases { XCTAssertEqual(SandboxClassifier.httpBlocked(outcome), expected) }
  }

  func testWebViewAllowed() {
    XCTAssertEqual(SandboxClassifier.webViewAllowed(true), SandboxResult(passed: true, detail: "allow-listed page loaded"))
    XCTAssertEqual(SandboxClassifier.webViewAllowed(false), SandboxResult(passed: false, detail: "allow-listed page did not load"))
  }

  func testWebViewBlocked() {
    XCTAssertEqual(SandboxClassifier.webViewBlocked(false), SandboxResult(passed: true, detail: "blocked (did not load)"))
    XCTAssertEqual(SandboxClassifier.webViewBlocked(true, url: "https://example.com/"), SandboxResult(passed: false, detail: "loaded blocked host: https://example.com/"))
    XCTAssertEqual(SandboxClassifier.webViewBlocked(true), SandboxResult(passed: false, detail: "loaded blocked host: "))
  }
}
