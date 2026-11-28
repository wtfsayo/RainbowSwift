import Foundation
import CryptoKit

// externalAssetsQuery.ts:44 and queryClient.ts:58-64: persisterVersion 1, buster 2, four-week maxAge.
enum ExternalTokenCache {
  private static let maxAge: TimeInterval = 4 * 7 * 24 * 60 * 60
  private static let eviction = WalletDataCache.EvictionPolicy(prefix: "external-token-", limit: 512)

  private static func name(chainID: Int, query: String) -> String {
    let digest = SHA256.hash(data: Data(query.utf8)).map { String(format: "%02x", $0) }.joined()
    return "\(eviction.prefix)\(chainID)-\(digest)"
  }

  static func cached(address: String, chainID: Int, currency: String, query: String) -> [String: Any]? {
    guard let data = WalletDataCache.load(Data.self, name: name(chainID: chainID, query: query), address: address, currency: currency, version: 2, maxAge: maxAge, eviction: eviction) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
  }

  static func fetch(address: String, chainID: Int, currency: String, query: String) async throws -> [String: Any] {
    guard let url = URL(string: Env.metadataGraphQLURL) else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "operationName": "externalToken", "variables": ["address": address, "chainId": chainID, "currency": currency]])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let payload = envelope["data"] as? [String: Any],
          let token = payload["token"] as? [String: Any] else { throw URLError(.badServerResponse) }
    let encoded = try JSONSerialization.data(withJSONObject: token)
    WalletDataCache.save(encoded, name: name(chainID: chainID, query: query), address: address, currency: currency, version: 2, eviction: eviction)
    return token
  }
}
