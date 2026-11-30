// Port of src/features/sports/data/sportsStore.ts
import Foundation
import Observation

struct SportsScope: Decodable, Identifiable {
  let id: String
  let name: String
  let imageUrl: String?
  let color: String?
  let browseTarget: String?
  let competitions: [SportsScope]?
}

struct SportsCatalog: Decodable {
  let sports: [SportsScope]
  let prominentScopeIds: [String]
  let liveGroupIds: [String]

  var scopes: [SportsScope] { sports.flatMap { [$0] + ($0.competitions ?? []) } }
  func scope(_ id: String) -> SportsScope? { scopes.first { $0.id == id } }
  func parent(_ id: String) -> SportsScope? { sports.first { $0.competitions?.contains { $0.id == id } == true } }
}

struct SportsOutcome: Decodable {
  let eventId: String?
  let marketId: String?
  let tokenId: String?
  let outcomeIndex: Int?
  let priceUsd: String?
}
struct SportsMoneyline: Decodable { let kind: String; let draw: SportsOutcome? }
struct SportsParticipant: Decodable {
  let id: String?
  let name: String
  let shortName: String?
  let imageUrl: String?
  let color: String?
  let moneylineOutcome: SportsOutcome?
}
struct SportsScoreValue: Decodable { let value: Int; let tieBreak: Int? }
struct SportsScore: Decodable {
  let kind: String?
  let first: SportsScoreValue?
  let second: SportsScoreValue?
  let winner: String?
}
struct SportsGame: Decodable, Identifiable {
  let id: String
  let competitionIds: [String]
  let startTime: String?
  let participants: [SportsParticipant]
  let moneyline: SportsMoneyline?
  let status: String
  let interruption: String?
  let period: String?
  let clock: String?
  let scoreColumns: [SportsScore]
  let volumeUsd: String?
}
private struct SportsResult: Decodable { let catalog: SportsCatalog?; let games: [SportsGame]?; let nextPageToken: String? }
private struct SportsResponse: Decodable { let result: SportsResult }

@MainActor @Observable final class SportsStore {
  private(set) var catalog: SportsCatalog?
  private(set) var games: [SportsGame] = []
  private(set) var eventGames: [String: SportsGame] = [:]
  private(set) var isLoading = false
  private(set) var error: String?
  private(set) var errorStatusCode: Int?
  private(set) var eventRefreshErrors: [String: String] = [:]
  private(set) var nextPageToken: String?
  private(set) var searchQuery: String?
  var destination = "live"
  private var requestID = UUID()

  func load(_ destination: String) async {
    if self.destination != destination || searchQuery != nil { games = [] }
    self.destination = destination
    searchQuery = nil
    nextPageToken = nil
    let id = UUID()
    requestID = id
    isLoading = true
    errorStatusCode = nil
    error = nil
    do {
      // RN sportsStore.ts:217-218 refreshes the catalog on the All Sports page.
      if catalog == nil || destination == "all" {
        let result = try await request(path: "catalog", query: [])
        guard requestID == id, !Task.isCancelled else { return }
        catalog = result.catalog
      }
      if destination == "all" {
        games = []
      } else {
        // RN browse.ts:24-35 uses the device's local calendar and seven calendar days.
        let calendar = Calendar.autoupdatingCurrent
        let start = calendar.startOfDay(for: Date())
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let query: [URLQueryItem] = destination == "live" ? [] : [
          URLQueryItem(name: "scopeId", value: destination),
          URLQueryItem(name: "windowStartTime", value: formatter.string(from: start)),
          URLQueryItem(name: "todayCutoffTime", value: formatter.string(from: calendar.date(byAdding: .day, value: 1, to: start)!)),
          URLQueryItem(name: "windowEndTime", value: formatter.string(from: calendar.date(byAdding: .day, value: 7, to: start)!)),
        ]
        let result = try await request(path: destination == "live" ? "live" : "games", query: query)
        guard requestID == id, !Task.isCancelled else { return }
        if let catalog = result.catalog { self.catalog = catalog }
        games = result.games ?? []
      }
      guard requestID == id, !Task.isCancelled else { return }
      isLoading = false
    } catch {
      guard requestID == id, !Task.isCancelled else { return }
      // RN sportsPageStore.ts:167 shows an error without discarding cached rows.
      self.error = error.localizedDescription
      if case PlatformAPIError.http(let status, _) = error { errorStatusCode = status }
      isLoading = false
    }
  }

  func search(_ text: String, more: Bool = false) async {
    let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !more || (!isLoading && searchQuery == query && nextPageToken != nil && games.count < 30) else { return }
    // RN sportsStore.ts:248-258,288-313 retains loaded pages on refresh and caps results at 30.
    let sameSearch = searchQuery == query
    let minimumCount = more ? min(30, games.count + 1) : (sameSearch ? max(1, games.count) : 1)
    var pageToken = more ? nextPageToken : nil
    var collected = more ? games : []
    let id = UUID()
    requestID = id
    searchQuery = query
    isLoading = !query.isEmpty
    error = nil
    errorStatusCode = nil
    if !sameSearch { games = []; nextPageToken = nil }
    guard !query.isEmpty else { games = []; nextPageToken = nil; isLoading = false; return }
    // RN browse.ts:24-35 applies the same local window to search.
    let calendar = Calendar.autoupdatingCurrent
    let start = calendar.startOfDay(for: Date())
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let items = [
      URLQueryItem(name: "query", value: query),
      URLQueryItem(name: "windowStartTime", value: formatter.string(from: start)),
      URLQueryItem(name: "windowEndTime", value: formatter.string(from: calendar.date(byAdding: .day, value: 7, to: start)!)),
    ]
    do {
      var restarted = false
      var seen = Set(collected.map(\.id))
      while true {
        var pageItems = items
        if let pageToken { pageItems.append(URLQueryItem(name: "pageToken", value: pageToken)) }
        let result: SportsResult
        do {
          result = try await request(path: "search", query: pageItems)
        } catch PlatformAPIError.http(400, _) where pageToken != nil && !restarted {
          // RN sportsStore.ts:273-283 restarts expired continuation tokens.
          restarted = true
          pageToken = nil
          collected = []
          seen = []
          continue
        }
        guard requestID == id, !Task.isCancelled else { return }
        if let catalog = result.catalog { self.catalog = catalog }
        for game in result.games ?? [] where collected.count < 30 {
          if seen.insert(game.id).inserted { collected.append(game) }
        }
        pageToken = result.nextPageToken
        if pageToken == nil || collected.count >= minimumCount || collected.count >= 30 { break }
      }
      games = collected
      nextPageToken = collected.count < 30 ? pageToken : nil
      isLoading = false
    } catch {
      guard requestID == id, !Task.isCancelled else { return }
      self.error = error.localizedDescription
      if case PlatformAPIError.http(let status, _) = error { errorStatusCode = status }
      isLoading = false
    }
  }

  func refreshEvent(_ eventId: String) async {
    do {
      let result = try await request(path: "games/lookup", query: [URLQueryItem(name: "eventIds", value: eventId)])
      guard !Task.isCancelled else { return }
      if let catalog = result.catalog { self.catalog = catalog }
      if let game = result.games?.first { eventGames[eventId] = game }
      eventRefreshErrors.removeValue(forKey: eventId)
    } catch {
      guard !Task.isCancelled else { return }
      eventRefreshErrors[eventId] = error.localizedDescription
    }
  }

  private func request(path: String, query: [URLQueryItem]) async throws -> SportsResult {
    do {
      let response: SportsResponse = try await PlatformClient().get("/sports/" + path, query: query)
      return response.result
    } catch PlatformAPIError.http(let status, _) {
      throw PlatformAPIError.http(status, "Sports request failed")
    }
  }
}
