import Foundation
import Observation


/// A wallet request raised by a dapp page that needs the user's decision (RN: dapp-browser handlers → Routes.CONFIRM_REQUEST /
/// connect approval). The provider bridge creates it; the request UI resolves it with `approve()` or `reject()`.
struct DappRequest: Identifiable {
  enum Approval {
    case standard
    case transaction(TransferSigner.Fee?)
    case connection(account: Account, chainID: Int)
  }

  enum Kind {
    case connect(proposedAddress: String?)
    case switchNetwork(address: String)
    case personalSign(message: Data, address: String)
    case signTypedData(json: String, address: String, method: String)
    case sendTransaction(DappTransaction)
  }

  let id = UUID()
  let origin: URL
  let kind: Kind
  var chainID: Int = 1
  var isBrowser = true
  var dappName: String? = nil
  var dappImageURL: URL? = nil
  /// Performs the approved action and returns its JSON-RPC result.
  let approve: (Approval) async throws -> Any
  /// Rejects the request, preserving an approval failure when one caused cancellation.
  let reject: (Error?) -> Void
}

/// eth_sendTransaction params as sent by the page (hex quantities kept verbatim).
struct DappTransaction {
  let from: String
  let to: String?
  let value: String?
  let data: String?
  let gas: String?
}

/// Pending dapp requests, one at a time like the source. The browser presents `current`; the bridge enqueues.
@Observable
final class DappRequestQueue {
  enum WalletConnectPresentation {
    case proposal(WalletConnectService.Proposal)
    case request(DappRequest)
    case notice(WalletConnectService.Notice)
  }

  func presentation(proposals: [WalletConnectService.Proposal], notice: WalletConnectService.Notice?) -> WalletConnectPresentation? {
    if let proposal = proposals.first { return .proposal(proposal) }
    if let current { return .request(current) }
    if let notice { return .notice(notice) }
    return nil
  }

  private(set) var current: DappRequest?
  private var resolving = false
  private var waiting: [DappRequest] = []

  func enqueue(_ request: DappRequest) {
    if current == nil { current = request } else { waiting.append(request) }
  }

  func approve(_ request: DappRequest, with approval: DappRequest.Approval, keepOnFailure: Bool = false, failureDelay: Duration? = nil) async throws {
    guard current?.id == request.id, !resolving else { return }
    resolving = true
    do {
      _ = try await request.approve(approval)
      advance()
    } catch {
      if keepOnFailure {
        resolving = false
      } else {
        // RN SignTransactionSheet.tsx:288-302 delays rejection after signing failure.
        if let failureDelay { try? await Task.sleep(for: failureDelay) }
        request.reject(error)
        advance()
      }
      throw error
    }
  }

  func reject(_ request: DappRequest) {
    guard current?.id == request.id, !resolving else { return }
    resolving = true
    request.reject(nil)
    advance()
  }

  private func advance() {
    current = waiting.isEmpty ? nil : waiting.removeFirst()
    resolving = false
  }
}

enum DappMetadataClient {
  static func graph(_ query: String, variables: [String: Any]) async throws -> [String: Any] {
    let data = try await graphData(query, variables: variables)
    guard let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let result = envelope["data"] as? [String: Any] else { throw RPCError.badResponse }
    return result
  }

  static func graph<Response: Decodable>(_ query: String, variables: [String: Any], response: Response.Type) async throws -> Response {
    let data = try await graphData(query, variables: variables)
    return try JSONDecoder().decode(response, from: data)
  }

  private static func graphData(_ query: String, variables: [String: Any]) async throws -> Data {
    guard let url = URL(string: Env.metadataGraphQLURL) else { throw RPCError.badResponse }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw RPCError.badResponse }
    return data
  }
}


@MainActor enum DappSimulationClient {
  static func supports(_ kind: DappRequest.Kind) -> Bool {
    switch kind {
    case .sendTransaction, .signTypedData: return true
    default: return false
    }
  }

  static func load(_ request: DappRequest, chainID: Int) async throws -> DappSimulationResult {
    let variables: [String: Any]
    let query: String
    let operation: String
    switch request.kind {
    case .sendTransaction(let transaction):
      var input: [String: String] = [
        "from": transaction.from, "data": transaction.data ?? "0x", "value": transaction.value ?? "0x0"
      ]
      if let to = transaction.to { input["to"] = to }
      variables = ["chainId": chainID, "transactions": [input],
                   "domain": request.origin.absoluteString, "currency": NativeCurrency.selected.code.lowercased()]
      query = DappSimulationResult.query
      operation = "simulateTransactions"
    case .signTypedData(let json, let address, let method):
      variables = ["address": address, "chainId": chainID,
                   "message": ["method": method, "params": [json]], "domain": request.origin.absoluteString]
      query = DappSimulationResult.messageQuery
      operation = "simulateMessage"
    default: throw RPCError.badResponse
    }
    let data = try await TransactionSimulationClient.request(query: query, operation: operation, variables: variables)
    let payload = try JSONDecoder().decode(DappSimulationEnvelope.self, from: data).data
    guard var result = operation == "simulateMessage" ? payload?.simulateMessage : payload?.simulateTransactions?.first ?? nil else {
      throw RPCError.badResponse
    }
    if result.simulation == nil && result.error == nil {
      result.simulation = .init(inbound: [], out: [], approvals: [], meta: nil)
    }
    return result
  }
}
struct DappSimulationEnvelope: Decodable {
  struct Payload: Decodable {
    let simulateTransactions: [DappSimulationResult?]?
    let simulateMessage: DappSimulationResult?
  }
  let data: Payload?
}
struct DappSimulationAsset: Decodable {
  let assetCode: String?
  let network: String?
  let type: String?
  let decimals: Int?
  let iconURL: String?
  let name: String?
  let symbol: String?
}

struct DappSimulationResult: Decodable {
  struct Failure: Decodable { let type: String? }
  struct Scan: Decodable { let result: String? }
  struct Target: Decodable {
    let address: String?
    let name: String?
    let function: String?
    let created: String?
    let sourceCodeStatus: String?
  }
  struct Change: Decodable {
    let asset: DappSimulationAsset?
    let quantity: String?
    let price: Double?
  }
  struct Approval: Decodable {
    let asset: DappSimulationAsset?
    let quantityAllowed: String?
  }
  struct Changes: Decodable {
    struct Meta: Decodable { let to: Target?; let transferTo: Target? }
    let inbound: [Change]?
    let out: [Change]?
    let approvals: [Approval]?
    let meta: Meta?
    enum CodingKeys: String, CodingKey { case inbound = "in", out, approvals, meta }
  }
  let error: Failure?
  let scanning: Scan?
  var simulation: Changes?

  static let query = """
    query simulateTransactions($chainId: Int!, $transactions: [Transaction!], $domain: String, $currency: String) {
      simulateTransactions(chainID: $chainId, transactions: $transactions, domain: $domain, currency: $currency) {
        error { type }
        scanning { result description }
        simulation {
          in { asset { assetCode decimals iconURL name network symbol type } quantity price }
          out { asset { assetCode decimals iconURL name network symbol type } quantity price }
          approvals { asset { assetCode decimals iconURL name network symbol type } quantityAllowed }
          meta { to { address name function created sourceCodeStatus } transferTo { address } }
        }
      }
    }
    """

  static let messageQuery = """
    query simulateMessage($address: String!, $chainId: Int!, $message: Message!, $domain: String!) {
      simulateMessage(address: $address, chainID: $chainId, message: $message, domain: $domain) {
        error { type }
        scanning { result description }
        simulation {
          in { asset { assetCode decimals iconURL name network symbol type } quantity price }
          out { asset { assetCode decimals iconURL name network symbol type } quantity price }
          approvals { asset { assetCode decimals iconURL name network symbol type } quantityAllowed }
          meta { to { address name function created sourceCodeStatus } }
        }
      }
    }
    """
}
