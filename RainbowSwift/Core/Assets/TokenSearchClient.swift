import Foundation

struct TokenSearchClient {
  private struct Response: Decodable { let data: [DiscoverToken] }

  func search(_ query: String) async throws -> [DiscoverToken] {
    if query.isEmpty {
      return try await request(path: "/v3/tokens/1/", queryItems: [
        URLQueryItem(name: "list", value: "verifiedAssets"), URLQueryItem(name: "query", value: "")
      ])
    }
    return try await request(path: "/v3/tokens/", queryItems: [URLQueryItem(name: "query", value: query)])
  }

  func verified(chainId: Int) async throws -> [DiscoverToken] {
    try await request(path: "/v3/tokens/\(chainId)/", queryItems: [URLQueryItem(name: "list", value: "verifiedAssets")])
  }

  private func request(path: String, queryItems: [URLQueryItem]) async throws -> [DiscoverToken] {
    var components = URLComponents(string: Env.tokenSearchURL + path)
    components?.queryItems = queryItems
    guard let url = components?.url else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    let response: Response = try await decodeSuccessfulResponse(request)
    return response.data
  }
}
