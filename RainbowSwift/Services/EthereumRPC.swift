import Foundation

/// JSON-RPC client for public Ethereum nodes (the Rainbow RPC proxy is not used).
///
/// Mainnet is read-only here (ENS lookups, `eth_call`); transactions are only ever broadcast to Sepolia.
struct EthereumRPC {
  let endpoint: URL

  /// Public Sepolia endpoint (no key required, rate-limited). The only network sends go to.
  static let sepolia = EthereumRPC(
    endpoint: URL(string: "https://ethereum-sepolia-rpc.publicnode.com")!
  )

  /// Public mainnet endpoint for reads only.
  static let mainnetReadOnly = EthereumRPC(
    endpoint: URL(string: "https://ethereum-rpc.publicnode.com")!
  )

  private var session: URLSession {
    let c = URLSessionConfiguration.ephemeral
    c.timeoutIntervalForRequest = 15
    return URLSession(configuration: c)
  }

  // MARK: - Requests

  /// Balance in wei.
  func balance(address: String) async throws -> Decimal {
    try await quantity("eth_getBalance", [address.lowercased(), "latest"])
  }

  func nonce(address: String) async throws -> Int {
    try await intQuantity("eth_getTransactionCount", [address.lowercased(), "pending"])
  }

  /// Gas price in wei.
  func gasPrice() async throws -> Decimal {
    try await quantity("eth_gasPrice", [String]())
  }

  /// Estimates gas for a transaction; value is an integer amount in wei.
  func estimateGas(from: String, to: String, value: Decimal?, data: Data?) async throws -> Decimal {
    var transaction = ["from": from, "to": to]
    if let value {
      var input = value
      var whole = Decimal()
      NSDecimalRound(&whole, &input, 0, .down)
      guard !value.isNaN, value >= 0, value == whole else { throw RPCError.badResponse }
      let digits = Data.bigEndianDecimal(AmountFormatting.plainString(value)).hexString.drop { $0 == "0" }
      transaction["value"] = digits.isEmpty ? "0x0" : "0x" + String(digits)
    }
    if let data {
      transaction["data"] = "0x" + data.hexString
    }
    return try await quantity("eth_estimateGas", [transaction])
  }

  func chainID() async throws -> Int {
    try await intQuantity("eth_chainId", [String]())
  }

  /// Broadcasts a signed raw transaction. Returns the tx hash.
  func sendRawTransaction(signedHex: String) async throws -> String {
    try await call("eth_sendRawTransaction", ["0x" + signedHex])
  }

  /// `eth_call` at the latest block. `data` and the result are 0x-prefixed hex.
  func ethCall(to: String, data: String) async throws -> String {
    try await call("eth_call", [["to": to, "data": data], "latest"])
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

private extension EthereumRPC {
  func quantity(_ method: String, _ params: [Any]) async throws -> Decimal {
    let hex: String = try await call(method, params)
    guard let value = Decimal(hexQuantity: hex) else { throw RPCError.badResponse }
    return value
  }

  func intQuantity(_ method: String, _ params: [Any]) async throws -> Int {
    NSDecimalNumber(decimal: try await quantity(method, params)).intValue
  }
}

extension Decimal {
  /// Exact value of a JSON-RPC hex quantity ("0x1bc16d674ec80000"); nil for malformed input.
  init?(hexQuantity: String) {
    let digits = hexQuantity.hasPrefix("0x") ? hexQuantity.dropFirst(2) : Substring(hexQuantity)
    guard !digits.isEmpty else { return nil }
    var value = Decimal(0)
    for character in digits {
      guard let digit = character.hexDigitValue else { return nil }
      value = value * 16 + Decimal(digit)
    }
    self = value
  }
}
