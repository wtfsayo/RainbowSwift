// Port of src/resources/transactions/transactionSimulation.ts
import Foundation

enum TransactionSimulationClient {
  static func request(query: String, operation: String, variables: [String: Any]) async throws -> Data {
    guard let url = URL(string: Env.metadataGraphQLURL) else { throw RPCError.badResponse }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": query, "operationName": operation, "variables": variables
    ])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw RPCError.badResponse }
    return data
  }

  static func estimate(chainID: Int, transactions: [[String: String]], support: BackendNetwork.EnabledServices.Simulation? = nil) async throws -> Decimal {
    let results = try await estimates(chainID: chainID, transactions: transactions, support: support)
    return try results.reduce(Decimal.zero) { total, value in
      guard let value, value > 0 else { throw RPCError.badResponse }
      return total + value
    }
  }

  static func estimates(chainID: Int, transactions: [[String: String]], support: BackendNetwork.EnabledServices.Simulation? = nil) async throws -> [Decimal?] {
    guard !transactions.isEmpty, support.map({ $0.enabled && (transactions.count == 1 || $0.bulk) }) ?? true else {
      throw RPCError.badResponse
    }
    struct Envelope: Decodable {
      struct Payload: Decodable {
        struct Result: Decodable {
          struct Gas: Decodable { let estimate: String? }
          let gas: Gas?
        }
        let simulateTransactions: [Result?]?
      }
      let data: Payload?
    }
    let query = """
      query simulateTransactions($chainId: Int!, $transactions: [Transaction!], $domain: String, $currency: String) {
        simulateTransactions(chainID: $chainId, transactions: $transactions, domain: $domain, currency: $currency) {
          error { message type }
          scanning { result description }
          gas { used estimate }
          report { url }
          simulation {
            in { asset { ...transactionSimulationAsset } price quantity }
            out { asset { ...transactionSimulationAsset } price quantity }
            approvals {
              asset { ...transactionSimulationAsset }
              spender { ...target }
              quantityAllowed quantityAtRisk
            }
            meta { transferTo { ...target } to { ...target } }
            delegation { address name iconURL created sourceCodeStatus }
          }
        }
      }
      fragment transactionSimulationAsset on TransactionSimulationAsset {
        assetCode decimals iconURL name network symbol type interface tokenId status
      }
      fragment target on TransactionSimulationTarget {
        address name iconURL function created sourceCodeStatus
      }
      """
    let data = try await request(query: query, operation: "simulateTransactions", variables: ["chainId": chainID, "transactions": transactions])
    guard let results = try JSONDecoder().decode(Envelope.self, from: data).data?.simulateTransactions,
          results.count == transactions.count, !results.isEmpty else { throw RPCError.badResponse }
    return results.map { $0?.gas?.estimate.flatMap { Decimal(string: $0) } }
  }
}
