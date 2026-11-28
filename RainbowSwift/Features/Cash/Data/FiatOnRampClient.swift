// Port of src/resources/f2c/index.ts
import Foundation

// Port of src/resources/f2c/index.ts:16-39.
struct FiatOnRampClient {
  enum ProviderPolicy: String {
    case ramp, coinbase, moonpay, stripe

    var assetName: String { rawValue.capitalized }
    func queryItems(address: String) -> [URLQueryItem] {
      var items = [URLQueryItem(name: "destinationAddress", value: address)]
      if self == .moonpay {
        let sessionID = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(21))
        items.append(URLQueryItem(name: "redirectUri", value: "https://rnbw.app/f2c?provider=\(rawValue)&sessionId=\(sessionID)"))
      }
      return items
    }
  }
  struct Provider: Decodable, Identifiable {
    struct Method: Decodable { let type: String }
    struct Metadata: Decodable { let accentColor: String; let accentForegroundColor: String? }
    struct Callout: Decodable { let type: String; let value: String?; let methods: [Method]?; let networks: [String]? }
    struct Content: Decodable { let title: String; let description: String; let callouts: [Callout] }
    let id: String
    let enabled: Bool
    let metadata: Metadata
    let content: Content
    var policy: ProviderPolicy? { ProviderPolicy(rawValue: id) }
  }
  private struct ProviderList: Decodable { let providers: [Provider]? }
  private struct Widget: Decodable { let url: String }
  #if DEBUG
  private let host = "https://f2c.rainbowdotme.workers.dev"
  #else
  private let host = "https://f2c.rainbow.me"
  #endif

  func providers() async throws -> [Provider] {
    guard let url = URL(string: host + "/v2/providers/list") else { throw URLError(.badURL) }
    let (data, response) = try await URLSession.shared.data(from: url)
    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else { throw URLError(.badServerResponse) }
    return (try JSONDecoder().decode(ProviderList.self, from: data).providers ?? []).filter { $0.policy != nil }
  }
  func widgetURL(providerID: String, address: String) async throws -> URL {
    guard let policy = ProviderPolicy(rawValue: providerID), var components = URLComponents(string: host + "/v1/providers/\(providerID)/create-widget-url") else { throw URLError(.badURL) }
    components.queryItems = policy.queryItems(address: address)
    guard let url = components.url else { throw URLError(.badURL) }
    let (data, response) = try await URLSession.shared.data(from: url)
    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
          let result = URL(string: try JSONDecoder().decode(Widget.self, from: data).url) else { throw URLError(.badServerResponse) }
    return result
  }
}
