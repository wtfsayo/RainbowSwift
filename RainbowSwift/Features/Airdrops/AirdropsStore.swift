// Port of src/state/claimables/airdropsStore.ts
import Foundation
import Observation

// src/state/claimables/airdropsStore.ts
struct Airdrop: Decodable, Identifiable {
  let claimable: AddysClaimable
  let asset: AddysClaimable.Asset
  var id: String { claimable.uniqueID }

  private enum CodingKeys: String, CodingKey { case asset }
  init(from decoder: Decoder) throws {
    claimable = try AddysClaimable(from: decoder)
    asset = try decoder.container(keyedBy: CodingKeys.self).decode(AddysClaimable.Asset.self, forKey: .asset)
  }
}

struct AirdropsResponse: Decodable {
  struct Pagination: Decodable {
    let currentPage: Int
    let next: Int?
    let pageSize: Int
    let totalElements: Int
    let totalPages: Int
    enum CodingKeys: String, CodingKey {
      case currentPage = "current_page", next, pageSize = "page_size", totalElements = "total_elements", totalPages = "total_pages"
    }
  }
  struct Payload: Decodable { let claimables: [Airdrop] }
  struct Metadata: Decodable { let status: String }
  let pagination: Pagination
  let payload: Payload
  let metadata: Metadata
}

struct RnbwAirdropResponse: Decodable {
  struct Balance: Decodable {
    let amountInDecimal: String
    let amountInWei: String
    let value: String
  }
  struct Result: Decodable {
    let airdropped: Balance
    let available: Balance
    let rnbwPrice: String
    let message: String?
  }
  let result: Result
}

@MainActor @Observable
final class AirdropsStore {
  private(set) var airdrops: [Airdrop] = []
  private(set) var pagination: AirdropsResponse.Pagination?
  private(set) var isLoading = false
  private(set) var error: Error?
  private var generation = 0
  private var address = ""
  private var currency = ""
  private var chainIDs: [Int] = []
  private let session: URLSession
  private let baseURL: String
  private let apiKey: String

  init(baseURL: String = Env.addysBaseURL, apiKey: String = Env.addysAPIKey, session: URLSession = .shared) {
    self.baseURL = baseURL
    self.apiKey = apiKey
    self.session = session
  }

  func load(address: String, currency: String, chainIDs: [Int]) async {
    generation += 1
    let requestGeneration = generation
    self.address = address
    self.currency = currency
    self.chainIDs = chainIDs
    airdrops = []
    pagination = nil
    isLoading = false
    await fetch(page: 1, size: 12, append: false)
    if generation == requestGeneration && airdrops.count == 12 { await loadNextPage() }
  }

  func refresh() async {
    generation += 1
    isLoading = false
    await fetch(page: 1, size: 100, append: false)
  }

  func loadNextPage() async {
    guard let page = pagination?.next else { return }
    await fetch(page: page, size: 100, append: true)
  }

  func markClaimed(_ id: String) {
    airdrops.removeAll { $0.id == id }
    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: claimKey(id))
  }

  private func claimKey(_ id: String) -> String { "airdrop-claimed-\(address.lowercased())-\(id)" }

  private func fetch(page: Int, size: Int, append: Bool) async {
    guard !isLoading else { return }
    isLoading = true
    error = nil
    let requestGeneration = generation
    do {
      guard !apiKey.isEmpty, let base = URL(string: baseURL) else { throw URLError(.badURL) }
      let endpoint = base.appendingPathComponent(chainIDs.map(String.init).joined(separator: ","))
        .appendingPathComponent(address).appendingPathComponent("claimables").appendingPathComponent("rainbow")
      guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else { throw URLError(.badURL) }
      components.queryItems = [URLQueryItem(name: "currency", value: currency.lowercased()), URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(size))]
      guard let url = components.url else { throw URLError(.badURL) }
      var request = URLRequest(url: url, timeoutInterval: 20)
      request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
      let (data, response) = try await session.data(for: request)
      guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
      let result = try JSONDecoder().decode(AirdropsResponse.self, from: data)
      guard result.metadata.status == "ok" else { throw URLError(.badServerResponse) }
      guard generation == requestGeneration else { return }
      let accepted = Set(["transaction", "multi_transaction", "sponsored"])
      let values = result.payload.claimables.filter { item in
        guard let type = item.claimable.actionType, accepted.contains(type), item.claimable.actions?.isEmpty == false else { return false }
        let timestamp = UserDefaults.standard.double(forKey: claimKey(item.id))
        return timestamp == 0 || Date().timeIntervalSince1970 - timestamp >= 300
      }
      airdrops = append ? airdrops + values : values
      pagination = result.pagination
      isLoading = false
    } catch {
      guard generation == requestGeneration else { return }
      self.error = error
      isLoading = false
    }
  }
}
