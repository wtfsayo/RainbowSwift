import Foundation

// Client for Rainbow's platform API, mirroring the RN app's calls:
//   src/resources/platform/client.ts        baseURL `${PLATFORM_BASE_URL}/v1`, Authorization: Bearer PLATFORM_API_KEY
//   src/state/assets/utils.ts               GET /assets/GetAssetUpdates {currency, chainIds, address}, timeout 20 s
//                                            → drop zero-quantity assets, sort by value descending
//   src/resources/transactions/consolidatedTransactions.ts
//                                            GET /transactions/ListTransactions {address, chainIds, currency(lowercased),
//                                            limit: 30, cursor?}
enum PlatformAPIError: LocalizedError {
  case missingKey
  case badURL
  case http(Int, String)

  var errorDescription: String? {
    switch self {
    case .missingKey: "PLATFORM_API_KEY is not set (run scripts/sync-env.sh)"
    case .badURL: "Invalid platform URL"
    case .http(let code, let body): "Platform API \(code): \(body)"
    }
  }
}

struct PlatformClient {
  static let consolidatedTransactionsLimit = 30
  static let userAssetsTimeout: TimeInterval = 20

  var baseURL: String = Env.platformBaseURL
  var apiKey: String = Env.platformAPIKey
  var session: URLSession = .shared

  // MARK: Request builders (pure, unit-tested against the source's params)

  func getAssetUpdatesRequest(address: String, currency: String, chainIds: [Int]) throws -> URLRequest {
    try request(
      path: "/assets/GetAssetUpdates",
      query: [
        URLQueryItem(name: "currency", value: currency),
        URLQueryItem(name: "chainIds", value: chainIds.map(String.init).joined(separator: ",")),
        URLQueryItem(name: "address", value: address),
      ],
      timeout: Self.userAssetsTimeout
    )
  }

  func listTransactionsRequest(address: String, currency: String, chainIds: [Int], cursor: String?) throws -> URLRequest {
    var query = [
      URLQueryItem(name: "address", value: address),
      URLQueryItem(name: "chainIds", value: chainIds.map(String.init).joined(separator: ",")),
      URLQueryItem(name: "currency", value: currency.lowercased()),
      URLQueryItem(name: "limit", value: String(Self.consolidatedTransactionsLimit)),
    ]
    if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
    return try request(path: "/transactions/ListTransactions", query: query, timeout: nil)
  }

  private func request(path: String, query: [URLQueryItem], timeout: TimeInterval?) throws -> URLRequest {
    guard !apiKey.isEmpty else { throw PlatformAPIError.missingKey }
    guard var components = URLComponents(string: baseURL + "/v1" + path) else { throw PlatformAPIError.badURL }
    if !query.isEmpty { components.queryItems = query }
    guard let url = components.url else { throw PlatformAPIError.badURL }
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    if let timeout { request.timeoutInterval = timeout }
    return request
  }

  // MARK: Fetching

  func get<T: Decodable>(_ path: String, query: [URLQueryItem], timeout: TimeInterval? = nil) async throws -> T {
    try await send(request(path: path, query: query, timeout: timeout))
  }

  func post<Body: Encodable, Response: Decodable>(_ path: String, body: Body) async throws -> Response {
    var request = try request(path: path, query: [], timeout: nil)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONEncoder().encode(body)
    return try await send(request)
  }

  /// fetchUserAssets: nil result → nil (no data yet); otherwise non-zero assets sorted by value, highest first.
  func fetchUserAssets(address: String, currency: String, chainIds: [Int]) async throws -> [UserAsset]? {
    let response: GetAssetsResponse = try await send(getAssetUpdatesRequest(address: address, currency: currency, chainIds: chainIds))
    guard let result = response.result else { return nil }
    return Self.filterAndSort(Array(result.values))
  }

  func fetchTransactions(address: String, currency: String, chainIds: [Int], cursor: String?) async throws -> ListTransactionsResponse {
    try await send(listTransactionsRequest(address: address, currency: currency, chainIds: chainIds, cursor: cursor))
  }

  /// filterZeroBalanceAssets + sort((a, b) => parseFloat(b.value) - parseFloat(a.value))
  static func filterAndSort(_ assets: [UserAsset]) -> [UserAsset] {
    assets
      .filter { (Decimal(string: $0.quantity) ?? 0) > 0 }
      .sorted { (Double($0.value) ?? 0) > (Double($1.value) ?? 0) }
  }

  private func send<T: Decodable>(_ request: URLRequest) async throws -> T {
    let (data, response) = try await session.data(for: request)
    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
      throw PlatformAPIError.http(http.statusCode, String(decoding: data.prefix(200), as: UTF8.self))
    }
    return try JSONDecoder().decode(T.self, from: data)
  }
}

func decodeSuccessfulResponse<T: Decodable>(_ request: URLRequest) async throws -> T {
  let (data, response) = try await URLSession.shared.data(for: request)
  guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
    throw URLError(.badServerResponse)
  }
  return try JSONDecoder().decode(T.self, from: data)
}
