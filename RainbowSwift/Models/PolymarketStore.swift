import Foundation
import Observation

struct PolymarketMarket: Decodable, Identifiable {
  let id: String
  let question: String
  let description: String?
  let groupItemTitle: String?
  let active: Bool?
  let closed: Bool?
  let outcomes: String?
  let outcomePrices: String?

  var outcomeNames: [String] { Self.array(outcomes) }
  var prices: [String] { Self.array(outcomePrices) }

  private static func array(_ value: String?) -> [String] {
    guard let value, let data = value.data(using: .utf8) else { return [] }
    return (try? JSONDecoder().decode([String].self, from: data)) ?? []
  }
}

struct PolymarketEvent: Decodable, Identifiable {
  let id: String
  let title: String
  let description: String?
  let icon: String?
  let volume: Double?
  let closed: Bool?
  let ended: Bool?
  let markets: [PolymarketMarket]?
}

@MainActor @Observable final class PolymarketStore {
  private(set) var event: PolymarketEvent?
  private(set) var isLoading = false
  private(set) var error: String?
  private var requestID = UUID()

  func load(eventId: String) async {
    let requestID = UUID()
    self.requestID = requestID
    isLoading = true
    error = nil
    do {
      var components = URLComponents(string: "https://gamma-api.polymarket.com")!
      components.path = "/events/" + eventId
      guard let url = components.url else { throw URLError(.badURL) }
      var request = URLRequest(url: url)
      request.timeoutInterval = 15
      let (data, response) = try await URLSession.shared.data(for: request)
      guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
        throw URLError(.badServerResponse)
      }
      let event = try JSONDecoder().decode(PolymarketEvent.self, from: data)
      guard self.requestID == requestID else { return }
      self.event = event
      isLoading = false
    } catch {
      guard self.requestID == requestID else { return }
      self.event = nil
      self.error = error.localizedDescription
      isLoading = false
    }
  }
}
