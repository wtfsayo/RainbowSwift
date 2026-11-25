import Foundation
import Observation

struct DiscoverToken: Decodable, Identifiable {
  let address: String
  let chainId: Int
  let name: String
  let symbol: String
  let iconURL: String?
  let isVerified: Bool
  let highLiquidity: Bool

  var id: String { "\(chainId):\(address.lowercased())" }

  enum CodingKeys: String, CodingKey {
    case address, chainId, name, symbol, isVerified, highLiquidity
    case iconURL = "icon_url"
  }

  init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    address = try values.decode(String.self, forKey: .address)
    chainId = try values.decode(LossyInt.self, forKey: .chainId).value
    name = try values.decode(String.self, forKey: .name)
    symbol = try values.decode(String.self, forKey: .symbol)
    iconURL = try values.decodeIfPresent(String.self, forKey: .iconURL)
    isVerified = try values.decodeIfPresent(Bool.self, forKey: .isVerified) ?? false
    highLiquidity = try values.decodeIfPresent(Bool.self, forKey: .highLiquidity) ?? false
  }
}

@MainActor @Observable final class DiscoverStore {
  var tokens: [DiscoverToken] = []
  var isLoading = false
  var error: String?
  private var requestGeneration = 0

  func search(_ query: String) async {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    requestGeneration += 1
    let generation = requestGeneration
    isLoading = true
    error = nil
    defer { if generation == requestGeneration { isLoading = false } }
    do {
      if !query.isEmpty { try await Task.sleep(for: .milliseconds(350)) }
      var components = URLComponents(string: Env.tokenSearchURL + "/v3/tokens" + (query.isEmpty ? "/1/" : "/"))
      components?.queryItems = query.isEmpty
        ? [URLQueryItem(name: "list", value: "verifiedAssets"), URLQueryItem(name: "query", value: "")]
        : [URLQueryItem(name: "query", value: query)]
      guard let url = components?.url else { throw URLError(.badURL) }
      var request = URLRequest(url: url)
      request.setValue("application/json", forHTTPHeaderField: "Accept")
      struct Response: Decodable { let data: [DiscoverToken] }
      let response: Response = try await decodeSuccessfulResponse(request)
      let results = response.data
      try Task.checkCancellation()
      guard generation == requestGeneration else { return }
      tokens = results.filter { token in
        query.count > 2 || token.iconURL != nil || token.address.lowercased() == query.lowercased() || token.symbol.lowercased() == query.lowercased()
      }
    } catch is CancellationError {
      return
    } catch {
      if !Task.isCancelled && generation == requestGeneration {
        tokens = []
        self.error = error.localizedDescription
      }
    }
  }
}
