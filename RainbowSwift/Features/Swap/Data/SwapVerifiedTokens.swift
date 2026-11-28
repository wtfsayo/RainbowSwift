// Port of src/__swaps__/resources/search/searchV2.ts
import Foundation
import Observation
// searchV2.ts:98–116, 355–371, 398–408, 598–653.
@MainActor @Observable final class SwapVerifiedTokens {
  static let shared = SwapVerifiedTokens()
  private static let key = "swapVerifiedTokenSearch"
  private(set) var tokens: [Int: [DiscoverToken]]
  private(set) var loading: Set<Int> = []
  private(set) var errors: [Int: String] = [:]

  private init() {
    if let data = UserDefaults.standard.data(forKey: Self.key),
       let cached = try? JSONDecoder().decode([Int: [DiscoverToken]].self, from: data) {
      tokens = cached
    } else {
      tokens = [:]
    }
  }

  func refresh(chainId: Int) async {
    guard loading.insert(chainId).inserted else { return }
    defer { loading.remove(chainId) }
    var components = URLComponents(string: Env.tokenSearchURL + "/v3/tokens/\(chainId)/")
    components?.queryItems = [URLQueryItem(name: "list", value: "verifiedAssets")]
    guard let url = components?.url else { return }
    var request = URLRequest(url: url)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    struct Response: Decodable { let data: [DiscoverToken] }
    do {
      let response: Response = try await decodeSuccessfulResponse(request)
      let ranked = response.data.enumerated().compactMap { index, token -> (Int, DiscoverToken)? in
        guard let asset = token.chainId == chainId ? token : token.onNetwork(chainId),
              asset.iconURL?.isEmpty == false else { return nil }
        return (index, asset)
      }.sorted {
        if $0.1.isNativeAsset != $1.1.isNativeAsset { return $0.1.isNativeAsset }
        if $0.1.highLiquidity != $1.1.highLiquidity { return $0.1.highLiquidity }
        let left = $0.1.networks?.count ?? 0, right = $1.1.networks?.count ?? 0
        return left == right ? $0.0 < $1.0 : left > right
      }
      guard !Task.isCancelled else { return }
      errors[chainId] = nil
      tokens[chainId] = ranked.prefix(24).map { $0.1 }
      if let data = try? JSONEncoder().encode(tokens) { UserDefaults.standard.set(data, forKey: Self.key) }
    } catch is CancellationError {
      return
    } catch {
      guard !Task.isCancelled else { return }
      errors[chainId] = error.localizedDescription
    }
  }
}
