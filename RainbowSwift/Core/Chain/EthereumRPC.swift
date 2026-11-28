import Foundation

struct TransferNetwork {
  let rpc: EthereumRPC
  let chainID: Int
  let name: String
  let explorer: URL?

  private static let networks = (try? BackendNetworksClient.bundledNetworks()) ?? []
  static var connectedToAnvil: Bool { UserDefaults.standard.bool(forKey: "connectedToAnvil") }
  static var mainnet: TransferNetwork { broadcasting(chainId: 1)! }
  static func chainName(_ chainID: Int) -> String? { networks.first { $0.id == chainID }?.name }
  static let sepolia = TransferNetwork(rpc: .sepolia, chainID: 11155111, name: "Sepolia", explorer: URL(string: "https://sepolia.etherscan.io"))

  static func broadcasting(chainId: Int) -> TransferNetwork? {
    guard let network = networks.first(where: { $0.id == chainId }),
          let endpoint = network.defaultRPC?.url,
          let url = URL(string: chainId == 1 && connectedToAnvil ? "http://127.0.0.1:8545" : endpoint + Env.rpcProxyAPIKey) else { return nil }
    return TransferNetwork(rpc: EthereumRPC(endpoint: url), chainID: chainId, name: network.label,
                           explorer: network.defaultExplorer?.url.flatMap(URL.init(string:)))
  }
}

struct TransferFeeHistory {
  let baseFee: Decimal
  let priorities: [Decimal]
}

struct TransactionReceipt {
  let status: Bool
  let blockNumber: Int
}

/// JSON-RPC client for Ethereum reads and the explicitly selected transfer network.
struct EthereumRPC {
  let endpoint: URL

  /// Public Sepolia endpoint (no key required, rate-limited).
  static let sepolia = EthereumRPC(
    endpoint: URL(string: "https://ethereum-sepolia-rpc.publicnode.com")!
  )

  /// Public mainnet endpoint for reads only.
  static let mainnetReadOnly = EthereumRPC(
    endpoint: URL(string: "https://ethereum-rpc.publicnode.com")!
  )

  private var session: URLSession {
    let c = URLSessionConfiguration.ephemeral
    c.timeoutIntervalForRequest = 120 // ethers JsonRpcProvider default (RN); cold fork reads can take tens of seconds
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

  func confirmedNonce(address: String) async throws -> Int {
    try await intQuantity("eth_getTransactionCount", [address.lowercased(), "latest"])
  }

  func transactionExists(hash: String) async throws -> Bool {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "jsonrpc": "2.0", "id": 1, "method": "eth_getTransactionByHash", "params": [hash]
    ])
    struct Transaction: Decodable { let hash: String }
    let (data, _) = try await session.data(for: request)
    let response = try JSONDecoder().decode(JSONRPCResponse<Transaction>.self, from: data)
    if let error = response.error { throw RPCError.node(error.message) }
    return response.result != nil
  }

  /// Gas price in wei.
  func gasPrice() async throws -> Decimal {
    try await quantity("eth_gasPrice", [String]())
  }

  func transferFeeHistory() async throws -> TransferFeeHistory {
    struct History: Decodable {
      let baseFeePerGas: [String]
      let reward: [[String]]
    }
    async let history: History = call("eth_feeHistory", ["0x1", "latest", [10, 50, 90]])
    async let suggested = quantity("eth_maxPriorityFeePerGas", [String]())
    let (result, fallback) = try await (history, suggested)
    guard let last = result.baseFeePerGas.last, let base = Decimal(hexQuantity: last),
          let rewards = result.reward.last, rewards.count == 3 else { throw RPCError.badResponse }
    let priorities = try rewards.map { value -> Decimal in
      guard let parsed = Decimal(hexQuantity: value) else { throw RPCError.badResponse }
      return parsed > 0 ? parsed : fallback
    }
    return TransferFeeHistory(baseFee: base, priorities: priorities)
  }

  /// Estimates gas for a transaction; value is an integer amount in wei.
  func estimateGas(from: String, to: String?, value: Decimal?, data: Data?) async throws -> Decimal {
    var transaction = ["from": from]
    if let to { transaction["to"] = to }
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

  func traceApprovalSlot(from: String, token: String, data: Data) async throws -> String {
    struct Ignored: Decodable { init(from decoder: Decoder) throws {} }
    struct Account: Decodable { let storage: [String: Ignored]? }
    struct Trace: Decodable { let stateDiff: [String: Account]? }
    let block = try await intQuantity("eth_blockNumber", [String]())
    guard block >= 20 else { throw RPCError.badResponse }
    let transaction = ["from": from, "to": token, "data": "0x" + data.hexString, "value": "0x0"]
    let trace: Trace = try await call("trace_call", [transaction, ["stateDiff"], "0x" + String(block - 20, radix: 16)])
    guard let account = trace.stateDiff?.first(where: { $0.key.lowercased() == token.lowercased() }),
          let slot = account.value.storage?.keys.first else { throw RPCError.badResponse }
    return slot
  }

  func callWithStateOverride(transaction: [String: String], token: String, slot: String, value: String) async throws {
    let override = [token: ["stateDiff": [slot: value]]]
    let _: String = try await call("eth_call", [transaction, "latest", override])
  }

  func transactionReceipt(hash: String) async throws -> TransactionReceipt? {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "jsonrpc": "2.0", "id": 1, "method": "eth_getTransactionReceipt", "params": [hash],
    ])
    struct Receipt: Decodable { let status: String; let blockNumber: String }
    let (data, _) = try await session.data(for: request)
    let response = try JSONDecoder().decode(JSONRPCResponse<Receipt>.self, from: data)
    if let error = response.error { throw RPCError.node(error.message) }
    guard let receipt = response.result else { return nil }
    guard receipt.status == "0x1" || receipt.status == "0x0",
          let block = Decimal(hexQuantity: receipt.blockNumber), block >= 0,
          block <= Decimal(Int.max) else { throw RPCError.badResponse }
    return TransactionReceipt(status: receipt.status == "0x1", blockNumber: NSDecimalNumber(decimal: block).intValue)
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
