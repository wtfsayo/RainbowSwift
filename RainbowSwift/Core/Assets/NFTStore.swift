import Foundation
import Observation

struct NFTCollection: Codable, Identifiable {
  let id: String
  let name: String
  let imageUrl: String?
  let totalCount: String
}

enum NFTJSONValue: Codable {
  case string(String), number(Double), bool(Bool), object([String: NFTJSONValue]), array([NFTJSONValue]), null

  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() { self = .null }
    else if let value = try? container.decode(Bool.self) { self = .bool(value) }
    else if let value = try? container.decode(Double.self) { self = .number(value) }
    else if let value = try? container.decode(String.self) { self = .string(value) }
    else if let value = try? container.decode([String: NFTJSONValue].self) { self = .object(value) }
    else { self = .array(try container.decode([NFTJSONValue].self)) }
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .string(let value): try container.encode(value)
    case .number(let value): try container.encode(value)
    case .bool(let value): try container.encode(value)
    case .object(let value): try container.encode(value)
    case .array(let value): try container.encode(value)
    case .null: try container.encodeNil()
    }
  }
}

struct UniqueToken: Codable, Identifiable {
  struct Images: Codable {
    let highResUrl: String?
    let lowResUrl: String?
    let animatedUrl: String?
    let mimeType: String?
    let animatedMimeType: String?
  }
  struct Trait: Codable {
    let trait_type: String?
    let value: NFTJSONValue?
  }


  let uniqueId: String
  let name: String?
  let acquiredAt: String?
  let description: String?
  let standard: String?
  let isSendable: Bool?
  let backgroundColor: String?
  let images: Images
  let type: String?
  let collectionName: String?
  let collectionUrl: String?
  let collectionDescription: String?
  let collectionImageUrl: String?
  let discordUrl: String?
  let twitterUrl: String?
  let websiteUrl: String?
  let marketplaceName: String?
  let marketplaceUrl: String?
  let floorPrice: NFTJSONValue?
  let traits: [Trait]?

  var id: String { uniqueId.lowercased() }
  var tokenId: String { String(uniqueId.split(separator: "_").last ?? "") }
  var contractAddress: String? {
    let parts = uniqueId.split(separator: "_")
    return parts.count >= 2 ? String(parts[parts.count - 2]) : nil
  }
  /// resources/nfts/utils.ts:9-20,58,80-84: legacy two-part ids (`contract_tokenId`) are mainnet NFTs.
  var network: String? {
    let parts = uniqueId.split(separator: "_", omittingEmptySubsequences: false)
    if parts.count == 2, AddressValidation.isValidAddress(String(parts[0])) { return "mainnet" }
    return parts.count >= 3 ? String(parts[0]) : nil
  }
}

struct NFTCollectionsPage: Decodable {
  let data: [NFTCollection]
  let totalCollections: Int?
  let nextPageKey: String?

  private enum CodingKeys: String, CodingKey { case data, totalCollections, nextPageKey }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    data = try container.decode([NFTCollection?].self, forKey: .data).compactMap { $0 }
    totalCollections = try container.decodeIfPresent(Int.self, forKey: .totalCollections)
    nextPageKey = try container.decodeIfPresent(String.self, forKey: .nextPageKey)
  }
}

struct NFTGraphQLResponse<Payload: Decodable>: Decodable {
  struct GraphQLError: Decodable { let message: String }
  let data: Payload?
  let errors: [GraphQLError]?
}

struct NFTCollectionsPayload: Decodable { let nftCollections: NFTCollectionsPage? }
struct NFTTokensPayload: Decodable { let nftsByCollection: [UniqueToken]? }

enum NFTStoreError: LocalizedError {
  case invalidURL, invalidResponse, graphQL(String)
  var errorDescription: String? {
    switch self {
    case .invalidURL: return "Invalid NFT service URL"
    case .invalidResponse: return "Invalid NFT service response"
    case .graphQL(let message): return message
    }
  }
}

struct NFTClient {
  var session: URLSession = .shared
  var endpoint: String = Env.arcGraphQLURL
  var apiKey: String = Env.arcGraphQLAPIKey

  func collections(address: String, pageKey: String?) async throws -> NFTCollectionsPage {
    var variables: [String: Any] = ["walletAddress": address, "limit": 12]
    if let pageKey { variables["pageKey"] = pageKey }
    let response: NFTGraphQLResponse<NFTCollectionsPayload> = try await query(
      "query getNftCollections($walletAddress: String!, $limit: Int, $pageKey: String) { nftCollections(walletAddress: $walletAddress, limit: $limit, pageKey: $pageKey) { data { id name imageUrl totalCount } totalCollections nextPageKey } }",
      name: "getNftCollections", variables: variables)
    guard let page = response.data?.nftCollections else { throw failure(response.errors) }
    return page
  }

  func tokens(address: String, collectionID: String) async throws -> [UniqueToken] {
    let response: NFTGraphQLResponse<NFTTokensPayload> = try await query(
      "query getNftsByCollection($walletAddress: String!, $collectionId: String!) { nftsByCollection(walletAddress: $walletAddress, collectionId: $collectionId) { name acquiredAt uniqueId description standard isSendable backgroundColor images { highResUrl lowResUrl mimeType animatedUrl animatedMimeType } type collectionName collectionUrl collectionDescription collectionImageUrl discordUrl twitterUrl websiteUrl marketplaceName marketplaceUrl floorPrice traits { trait_type value } } }",
      name: "getNftsByCollection", variables: ["walletAddress": address, "collectionId": collectionID])
    guard let tokens = response.data?.nftsByCollection else { throw failure(response.errors) }
    return tokens
  }

  private func query<T: Decodable>(_ document: String, name: String, variables: [String: Any]) async throws -> T {
    guard let url = URL(string: endpoint) else { throw NFTStoreError.invalidURL }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["query": document, "operationName": name, "variables": variables])
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw NFTStoreError.invalidResponse }
    return try JSONDecoder().decode(T.self, from: data)
  }

  private func failure<T>(_ errors: [NFTGraphQLResponse<T>.GraphQLError]?) -> NFTStoreError {
    guard let errors, !errors.isEmpty else { return .invalidResponse }
    return .graphQL(errors.map(\.message).joined(separator: "; "))
  }
}

@MainActor final class NFTInvalidation {
  static let shared = NFTInvalidation()
  private final class Observer {
    weak var store: NFTStore?
    init(_ store: NFTStore) { self.store = store }
  }
  private var observers: [Observer] = []

  func register(_ store: NFTStore) {
    observers.removeAll { $0.store == nil }
    observers.append(Observer(store))
  }

  func didSend(_ token: UniqueToken, from address: String) {
    guard let contract = token.contractAddress else { return }
    let collectionID = "\(token.network ?? "mainnet")_\(contract)"
    observers.removeAll { $0.store == nil }
    for observer in observers {
      observer.store?.refreshAfterSend(address: address, collectionID: collectionID)
    }
  }
}

@MainActor @Observable
final class NFTStore {
  private(set) var collections: [NFTCollection] = []
  private(set) var tokens: [String: [UniqueToken]] = [:]
  private(set) var hiddenTokens: [String] = []
  private(set) var showcaseTokens: [String] = []
  private(set) var nextPageKey: String?
  private(set) var isLoading = false
  private(set) var loadingCollections: Set<String> = []
  private(set) var error: String?
  private var address = ""
  private var client = NFTClient()
  private var lastPageFetchedAt: Date?
  private var lastInitialFetchedAt: Date?
  private var loadID = 0
  private var accountGeneration = 0
  private var preferenceGeneration = 0

  private struct CachedNFTs: Codable {
    let collections: [NFTCollection]
    let tokens: [String: [UniqueToken]]
    let nextPageKey: String?
    let lastPageFetchedAt: Date?
    var hiddenTokens: [String]?
    var showcaseTokens: [String]?
  }

  init() {
    if let address = WalletDataCache.selectedAddress { restore(address: address) }
    NFTInvalidation.shared.register(self)
  }

  func poll(address: String, isCurrent: () -> Bool) async {
    while !Task.isCancelled, isCurrent() {
      let fetch = Task { await load(address: address) }
      await fetch.value
      // RN state/nfts/constants.ts:4 sets the NFT stale time to ten minutes.
      do { try await Task.sleep(for: .seconds(600)) } catch { return }
    }
  }

  func refreshRequested(address: String) async {
    await load(address: address, staleTime: 0)
    await loadCollection(id: "mainnet_0x57f1887a8bf19b14fc0df6fd9b2acc9af147ea85", force: true)
  }

  fileprivate func refreshAfterSend(address: String, collectionID: String) {
    guard self.address.caseInsensitiveCompare(address) == .orderedSame else { return }
    Task {
      async let collection: Void = loadCollection(id: collectionID, force: true)
      async let collections: Void = load(address: address, staleTime: 5)
      _ = await (collection, collections)
    }
  }

  func restore(address: String) {
    guard self.address.caseInsensitiveCompare(address) != .orderedSame else { return }
    accountGeneration += 1
    loadID += 1
    isLoading = false
    loadingCollections = []
    self.address = address
    let cached = WalletDataCache.load(CachedNFTs.self, name: "nfts", address: address, version: 1)
    collections = cached?.collections ?? []
    tokens = cached?.tokens ?? [:]
    hiddenTokens = cached?.hiddenTokens ?? []
    showcaseTokens = cached?.showcaseTokens ?? []
    nextPageKey = cached?.nextPageKey
    lastPageFetchedAt = cached?.lastPageFetchedAt
    lastInitialFetchedAt = nil
  }

  private func persist() {
    WalletDataCache.saveDebounced(CachedNFTs(collections: collections, tokens: tokens, nextPageKey: nextPageKey, lastPageFetchedAt: lastPageFetchedAt, hiddenTokens: hiddenTokens, showcaseTokens: showcaseTokens), name: "nfts", address: address, version: 1)
  }

  func toggleHidden(_ token: UniqueToken) async {
    preferenceGeneration += 1
    let requestedAddress = address
    let generation = accountGeneration
    let previous = hiddenTokens
    let id = token.id
    let hiding = !hiddenTokens.contains(id)
    if hiding { hiddenTokens.append(id) } else { hiddenTokens.removeAll { $0 == id } }
    persist()
    do {
      let existing = try await RainbowPreferences.shared.ids(.hidden, address: requestedAddress)
      guard accountGeneration == generation else { return }
      let updatedHidden = hiddenTokens
      let saved = (try? await RainbowPreferences.shared.set(existing.isEmpty ? .`init` : .update, .hidden, address: requestedAddress, ids: updatedHidden)) ?? false
      guard saved else { throw NFTStoreError.invalidResponse }
      guard accountGeneration == generation else { return }
      if hiding, showcaseTokens.contains(id) {
        let updated = showcaseTokens.filter { $0 != id }
        do {
          let existingShowcase = try await RainbowPreferences.shared.ids(.showcase, address: requestedAddress)
          let savedShowcase = (try? await RainbowPreferences.shared.set(existingShowcase.isEmpty ? .`init` : .update, .showcase, address: requestedAddress, ids: updated)) ?? false
          guard accountGeneration == generation else { return }
          if savedShowcase { showcaseTokens = updated }
        } catch {
          guard accountGeneration == generation else { return }
          self.error = error.localizedDescription
        }
      }
    } catch {
      guard accountGeneration == generation else { return }
      hiddenTokens = previous
      self.error = error.localizedDescription
    }
    guard accountGeneration == generation else { return }
    persist()
  }

  func toggleShowcase(_ token: UniqueToken) async {
    preferenceGeneration += 1
    let requestedAddress = address
    let generation = accountGeneration
    let previous = showcaseTokens
    let id = token.id.lowercased()
    let adding = !showcaseTokens.contains { $0.lowercased() == id }
    if adding { showcaseTokens.append(id) } else { showcaseTokens.removeAll { $0.lowercased() == id } }
    persist()
    do {
      let existing = try await RainbowPreferences.shared.ids(.showcase, address: requestedAddress)
      guard accountGeneration == generation else { return }
      let saved = (try? await RainbowPreferences.shared.set(existing.isEmpty ? .`init` : .update, .showcase, address: requestedAddress, ids: showcaseTokens)) ?? false
      guard saved else { throw NFTStoreError.invalidResponse }
      guard accountGeneration == generation else { return }
      if adding, hiddenTokens.contains(where: { $0.lowercased() == id }) {
        await toggleHidden(token)
      }
    } catch {
      guard accountGeneration == generation else { return }
      showcaseTokens = previous
      self.error = error.localizedDescription
    }
    guard accountGeneration == generation else { return }
    persist()
  }

  func refreshTokenPreferences(address: String) async {
    guard self.address.caseInsensitiveCompare(address) == .orderedSame else { return }
    await refreshTokenPreferences(address: address, generation: accountGeneration)
  }

  private func refreshTokenPreferences(address: String, generation: Int) async {
    let generationAtStart = preferenceGeneration
    do {
      async let hidden = RainbowPreferences.shared.ids(.hidden, address: address)
      async let showcase = RainbowPreferences.shared.ids(.showcase, address: address)
      let values = try await (hidden, showcase)
      guard accountGeneration == generation, preferenceGeneration == generationAtStart else { return }
      hiddenTokens = values.0.map { $0.lowercased() }
      showcaseTokens = values.1.map { $0.lowercased() }
      persist()
    } catch {
      guard accountGeneration == generation else { return }
      self.error = error.localizedDescription
    }
  }

  func load(address: String, staleTime: TimeInterval = 600) async {
    if self.address.caseInsensitiveCompare(address) == .orderedSame,
       let fetchedAt = lastInitialFetchedAt, Date().timeIntervalSince(fetchedAt) < staleTime { return }
    if self.address.caseInsensitiveCompare(address) != .orderedSame {
      restore(address: address)
    }
    loadID += 1
    let currentLoad = loadID
    error = nil
    await refreshTokenPreferences(address: address, generation: accountGeneration)
    await fetchPage(address: address, loadID: currentLoad)
  }

  func loadNextPage() async {
    guard let pageKey = nextPageKey, !isLoading, !address.isEmpty else { return }
    let requestedAddress = address
    let currentLoad = loadID
    isLoading = true
    defer { if loadID == currentLoad { isLoading = false } }
    do {
      let page: NFTCollectionsPage
      var replacesCollections = false
      if let lastPageFetchedAt, Date().timeIntervalSince(lastPageFetchedAt) <= 30 {
        do {
          page = try await client.collections(address: requestedAddress, pageKey: pageKey)
        } catch {
          // RN state/nfts/createNftsStore.ts:313-315 retries the first page on any failure.
          guard !Task.isCancelled else { return }
          page = try await client.collections(address: requestedAddress, pageKey: nil)
          replacesCollections = true
        }
      } else {
        page = try await client.collections(address: requestedAddress, pageKey: nil)
        replacesCollections = true
      }
      guard loadID == currentLoad, address == requestedAddress, !Task.isCancelled else { return }
      if replacesCollections {
        var refreshed = page.data
        var next = page.nextPageKey
        if let cursor = next, !cursor.isEmpty {
          let secondPage = try await client.collections(address: requestedAddress, pageKey: cursor)
          guard loadID == currentLoad, address == requestedAddress, !Task.isCancelled else { return }
          var known = Set(refreshed.map { $0.id.lowercased() })
          refreshed += secondPage.data.filter { known.insert($0.id.lowercased()).inserted }
          next = secondPage.nextPageKey
        }
        collections = refreshed
        nextPageKey = next?.isEmpty == false ? next : nil
      } else {
        var known = Set(collections.map { $0.id.lowercased() })
        collections += page.data.filter { known.insert($0.id.lowercased()).inserted }
        nextPageKey = page.nextPageKey?.isEmpty == false ? page.nextPageKey : nil
      }
      lastPageFetchedAt = Date()
      persist()
      error = nil
    } catch {
      guard loadID == currentLoad, address == requestedAddress, !Task.isCancelled else { return }
      self.error = error.localizedDescription
    }
  }

  private func fetchPage(address: String, loadID: Int) async {
    guard !address.isEmpty else { return }
    isLoading = true
    defer { if self.loadID == loadID { isLoading = false } }
    do {
      let page = try await client.collections(address: address, pageKey: nil)
      guard self.loadID == loadID, self.address.caseInsensitiveCompare(address) == .orderedSame, !Task.isCancelled else { return }
      collections = page.data
      nextPageKey = page.nextPageKey?.isEmpty == false ? page.nextPageKey : nil
      lastPageFetchedAt = Date()
      lastInitialFetchedAt = Date()
      persist()
      error = nil
    } catch {
      guard self.loadID == loadID, self.address.caseInsensitiveCompare(address) == .orderedSame, !Task.isCancelled else { return }
      lastInitialFetchedAt = Date()
      self.error = error.localizedDescription
    }
  }

  func loadCollection(_ collection: NFTCollection) async {
    await loadCollection(id: collection.id, force: true)
  }

  func loadCollection(id: String, force: Bool = false) async {
    let key = id.lowercased()
    guard (force || tokens[key] == nil), !loadingCollections.contains(key), !address.isEmpty else { return }
    let requestedAddress = address
    let currentAccount = accountGeneration
    loadingCollections.insert(key)
    defer { if accountGeneration == currentAccount { loadingCollections.remove(key) } }
    do {
      let result = try await client.tokens(address: requestedAddress, collectionID: id)
      guard accountGeneration == currentAccount, !Task.isCancelled else { return }
      tokens[key] = result
      persist()
      error = nil
    } catch {
      guard accountGeneration == currentAccount, !Task.isCancelled else { return }
      self.error = error.localizedDescription
    }
  }
}
