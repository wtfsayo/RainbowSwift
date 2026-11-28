import Foundation
import XCTest
@testable import RainbowSwift

extension XCTestCase {
  /// Raw JSON-RPC against a local anvil fork, for test-only setup methods (anvil_*, evm_*, eth_sendTransaction).
  func forkRPC(_ network: TransferNetwork, _ method: String, _ params: [Any]) async throws -> Any {
    var request = URLRequest(url: network.rpc.endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": method, "params": params])
    let (data, _) = try await URLSession.shared.data(for: request)
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw RPCError.badResponse }
    if let error = object["error"] as? [String: Any] { throw RPCError.node(error["message"] as? String ?? "JSON-RPC error") }
    guard let result = object["result"] else { throw RPCError.badResponse }
    return result
  }

  /// Runs `body` inside an `evm_snapshot` and always reverts it, so fork state (allowances, balances, ENS controllers)
  /// never leaks into the next run of the long-lived fork.
  func withForkSnapshot(_ network: TransferNetwork, _ body: () async throws -> Void) async throws {
    let raw = try await forkRPC(network, "evm_snapshot", [])
    let snapshot = try XCTUnwrap(raw as? String)
    func revert() async throws {
      let reverted = try await forkRPC(network, "evm_revert", [snapshot])
      guard reverted as? Bool == true else { throw RPCError.badResponse }
    }
    do {
      try await body()
    } catch {
      do { try await revert() }
      catch { XCTFail("Failed to revert fork snapshot after test error: \(error)") }
      throw error
    }
    try await revert()
  }
}
