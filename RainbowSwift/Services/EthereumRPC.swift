import Foundation

/// JSON-RPC client for an Ethereum node. Sepolia testnet by default.
///
/// Testnet policy: this app is a design recreation — all live sends go to
/// Sepolia only. No mainnet RPC is wired anywhere.
struct EthereumRPC {
  let endpoint: URL

  /// Public Sepolia endpoints (no key required, rate-limited).
  static let sepolia = EthereumRPC(
    endpoint: URL(string: "https://ethereum-sepolia-rpc.publicnode.com")!
  )

  private var session: URLSession {
    let c = URLSessionConfiguration.ephemeral
    c.timeoutIntervalForRequest = 15
    return URLSession(configuration: c)
  }

  // MARK: - Requests

  func ethBalance(address: String) async throws -> Double {
    let hex: String = try await call("eth_getBalance", [address.lowercased(), "latest"])
    guard let wei = Double(hexString: hex.stripHexPrefix()) else { throw RPCError.badResponse }
    return wei / 1e18
  }

  func ethNonce(address: String) async throws -> Int {
    let hex: String = try await call("eth_getTransactionCount", [address.lowercased(), "pending"])
    guard let n = Int(hex.stripHexPrefix(), radix: 16) else { throw RPCError.badResponse }
    return n
  }

  func gasPriceGwei() async throws -> Double {
    let hex: String = try await call("eth_gasPrice", [String]())
    guard let wei = Double(hexString: hex.stripHexPrefix()) else { throw RPCError.badResponse }
    return wei / 1e9
  }

  func chainID() async throws -> Int {
    let hex: String = try await call("eth_chainId", [String]())
    guard let id = Int(hex.stripHexPrefix(), radix: 16) else { throw RPCError.badResponse }
    return id
  }

  /// Broadcasts a signed raw transaction. Returns the tx hash.
  func sendRawTransaction(signedHex: String) async throws -> String {
    try await call("eth_sendRawTransaction", ["0x" + signedHex])
  }

  // MARK: - Transport

  private func call<T: Decodable>(_ method: String, _ params: [Any]) async throws -> T {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let body: [String: Any] = [
      "jsonrpc": "2.0",
      "id": Int.random(in: 1...1_000_000),
      "method": method,
      "params": params,
    ]
    request.httpBody = try JSONSerialization.data(withJSONObject: body)

    let (data, _) = try await session.data(for: request)
    let response = try JSONDecoder().decode(JSONRPCResponse<T>.self, from: data)
    if let error = response.error {
      throw RPCError.node(error.message)
    }
    guard let result = response.result else { throw RPCError.badResponse }
    return result
  }
}

// MARK: - Errors

enum RPCError: LocalizedError {
  case badResponse
  case node(String)

  var errorDescription: String? {
    switch self {
    case .badResponse: "The node returned something unexpected"
    case .node(let message): message
    }
  }
}

// MARK: - Wire types

private struct JSONRPCResponse<T: Decodable>: Decodable {
  let result: T?
  let error: NodeError?
}

private struct NodeError: Decodable {
  let message: String
}

private extension String {
  func stripHexPrefix() -> String {
    hasPrefix("0x") ? String(dropFirst(2)) : self
  }
}

/// Hex string → Double for huge wei values (precision loss acceptable for display).
private func Double(hexString: String) -> Double? {
  var result = 0.0
  for ch in hexString {
    guard let digit = ch.wholeNumberValue, digit < 16 else { return nil }
    result = result * 16 + Double(digit)
  }
  return result
}
