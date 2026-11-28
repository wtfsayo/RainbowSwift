// Port of src/features/polymarket/utils/sports.ts
import Foundation
import Observation
import WalletCore

struct PolymarketMarket: Codable, Identifiable {
  let id: String
  let question: String
  let description: String?
  let groupItemTitle: String?
  let active: Bool?
  let closed: Bool?
  let outcomes: String?
  let outcomePrices: String?
  let lastTradePrice: Double?
  let volume: String?
  let oneDayPriceChange: Double?
  let bestAsk: Double?
  let bestBid: Double?
  let sportsMarketType: String?
  let slug: String?
  /// Gamma `conditionId`: keys the quote-fee lookup and seeds the market color (getColorBySeed(market.conditionId)).
  let conditionId: String?
  /// Market image (RN `market.icon`).
  let icon: String?
  /// Spread / total line (RN `market.line`), e.g. -3.5 or 215.5.
  let line: Double?
  /// Comma-separated series colors (`primary,secondary`), see `PolymarketTeamColors.marketColors`.
  let seriesColor: String?
  let negRisk: Bool?
  /// RN `market.version`: "v1" (CTF) or "v2" (PositionManager). Decides which ledger's token ids are tradable.
  let version: String?
  /// RN `clobTokenIds`: a JSON-encoded string array (v1 markets), e.g. "[\"123\",\"456\"]". Use `tokenIDs`.
  let clobTokenIds: String?
  /// RN `positionIds` (v2 markets): token ids in outcome order.
  let positionIds: [String]?
  /// RN `secondsDelay`: matching delay in seconds.
  let secondsDelay: Double?
  /// RN `orderPriceMinTickSize`: minimum price increment, e.g. 0.01 or 0.001.
  let orderPriceMinTickSize: Double?
  let umaResolutionStatus: String?
  let resolutionStatus: String?

  var isInReview: Bool {
    if version == "v2" { return resolutionStatus == "in_review" }
    guard version == nil || version == "v1", let umaResolutionStatus else { return false }
    return umaResolutionStatus != "resolved"
  }

  var outcomeNames: [String] { Self.array(outcomes) }
  var prices: [String] { Self.array(outcomePrices) }

  /// marketProtocol.ts getMarketTokenIds: CLOB asset ids in outcome order (positionIds for v2, clobTokenIds for v1),
  /// or [] when the version is unknown or the ids do not match the outcomes. Never mixes the two ledgers.
  var tokenIDs: [String] {
    let ids: [String]
    switch version {
    case "v2": ids = positionIds ?? []
    case "v1": ids = Self.array(clobTokenIds)
    default: return []
    }
    guard ids.count == outcomeNames.count, ids.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return [] }
    return ids
  }

  private static func array(_ value: String?) -> [String] {
    guard let value, let data = value.data(using: .utf8) else { return [] }
    return (try? JSONDecoder().decode([String].self, from: data)) ?? []
  }
}

struct PolymarketEvent: Codable, Identifiable {
  let id: String
  let title: String
  let subtitle: String?
  let description: String?
  let icon: String?
  let image: String?
  let volume: Double?
  let closed: Bool?
  let ended: Bool?
  let markets: [PolymarketMarket]?
  let showMarketImages: Bool?
  /// Game events only (RawPolymarketEvent): the ticker encodes `league-away-home-date` and keys the team lookup.
  let ticker: String?
  let slug: String?
  let gameId: Int?
  let homeTeamName: String?
  let awayTeamName: String?
  let endDate: String?
  let resolutionSource: String?
  let closedTime: String?
  let tags: [PolymarketEventTag]?
  let spreadsMainLine: Double?
  let totalsMainLine: Double?

  /// RN checks `if (event.gameId)`, so a gameId of 0 is not a game.
  var hasGame: Bool { (gameId ?? 0) != 0 }
}

struct PolymarketEventTag: Codable {
  let slug: String?
}

/// A team from the Gamma `/teams` endpoint (RawPolymarketTeamInfo + enrichTeamsWithColor).
struct PolymarketTeam: Identifiable, Equatable, Sendable {
  let id: Int
  let name: String
  let league: String
  let record: String?
  let logo: String?
  let abbreviation: String?
  let alias: String?
  /// `getHighContrastColor(team.color) ?? getColorBySeed(String(team.id))`.
  let color: PolymarketThemeColor
}

private struct RawPolymarketTeam: Decodable {
  let id: Int
  let name: String
  let league: String
  let record: String?
  let logo: String?
  let abbreviation: String?
  let alias: String?
  let color: String?

  var team: PolymarketTeam {
    PolymarketTeam(
      id: id, name: name, league: league, record: record, logo: logo, abbreviation: abbreviation, alias: alias,
      color: PolymarketTeamColors.highContrastColor(color) ?? PolymarketTeamColors.colorBySeed(String(id)))
  }
}

/// Port of the team fetching in src/features/polymarket/utils/sports.ts (fetchTeamsForEvent and helpers).
enum PolymarketTeamsAPI {
  private struct GameMetadata: Decodable {
    let teams: [String]
    let ordering: String?
  }

  /// leagues.ts: the only leagues whose Gamma team lookup id differs from the event slug prefix.
  private static let gammaLeagueIds = ["ufc": "mma", "cs2": "csgo", "val": "valorant", "lol": "league-of-legends", "sc2": "starcraft2"]

  /// fetchTeamsForEvent: both teams in away-then-home order, or nil when they cannot be resolved. Tries the ticker's
  /// team abbreviations first (more reliable), then the home/away names (from the event, else `/games`).
  static func fetchTeams(for event: PolymarketEvent) async -> [PolymarketTeam]? {
    await fetchTeams(ticker: event.ticker, homeTeamName: event.homeTeamName, awayTeamName: event.awayTeamName)
  }

  static func fetchTeams(ticker: String?, homeTeamName: String?, awayTeamName: String?) async -> [PolymarketTeam]? {
    guard let ticker, !ticker.isEmpty else { return nil }
    let gammaLeagueId = gammaLeagueId(for: ticker)

    if let abbreviations = parseTeamAbbreviations(fromTicker: ticker) {
      let requested = [abbreviations.away, abbreviations.home]
      let teams = await fetchTeamsByAbbreviations(requested, league: gammaLeagueId)
      if teams?.count == requested.count { return teams }
    }
    guard !Task.isCancelled else { return nil }

    var home = homeTeamName
    var away = awayTeamName
    if (away ?? "").isEmpty || (home ?? "").isEmpty, let metadata = await fetchGameMetadata(ticker: ticker) {
      // `ordering` is the order of the metadata's teams, not of the display, which is always away @ home.
      if metadata.ordering == "home" {
        home = metadata.teams.first
        away = metadata.teams.count > 1 ? metadata.teams[1] : nil
      } else {
        home = metadata.teams.count > 1 ? metadata.teams[1] : nil
        away = metadata.teams.first
      }
    }

    guard let home, !home.isEmpty, let away, !away.isEmpty, !Task.isCancelled else { return nil }
    let teams = await fetchTeamsByNames([away, home], league: gammaLeagueId)
    return teams?.count == 2 ? teams : nil
  }

  /// parseTeamAbbreviationsFromTicker: `league-away-home-date...`.
  static func parseTeamAbbreviations(fromTicker ticker: String) -> (away: String, home: String)? {
    let parts = ticker.split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count >= 4 else { return nil }
    return (String(parts[1]), String(parts[2]))
  }

  /// getGammaLeagueId: the event prefix, except for the leagues Gamma indexes under another id.
  static func gammaLeagueId(for value: String) -> String? {
    guard let slugId = value.split(separator: "-", omittingEmptySubsequences: false).first?.lowercased(), !slugId.isEmpty else { return nil }
    return gammaLeagueIds[slugId] ?? slugId
  }

  private static func fetchGameMetadata(ticker: String) async -> GameMetadata? {
    // For some game types this is unavailable and errors; that is expected, so failures are silent.
    await get(GameMetadata.self, path: "/games", query: [("ticker", ticker)])
  }

  private static func fetchTeamsByAbbreviations(_ abbreviations: [String], league: String?) async -> [PolymarketTeam]? {
    guard let raw = await get([RawPolymarketTeam].self, path: "/teams", query: teamQuery(league: league, key: "abbreviation", values: abbreviations)) else { return nil }
    return sortByAbbreviations(raw.map(\.team), abbreviations)
  }

  private static func fetchTeamsByNames(_ names: [String], league: String?) async -> [PolymarketTeam]? {
    guard let raw = await get([RawPolymarketTeam].self, path: "/teams", query: teamQuery(league: league, key: "name", values: names)) else { return nil }
    let teams = raw.map(\.team)
    if raw.count > names.count { return filterFetchedTeams(teams, names) }
    return sortByRequestedNames(teams, names)
  }

  private static func teamQuery(league: String?, key: String, values: [String]) -> [(String, String)] {
    var query: [(String, String)] = []
    if let league { query.append(("league", league)) }
    for value in values { query.append((key, value)) }
    return query
  }

  private static func normalized(_ value: String) -> String {
    value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }

  private static func sortByAbbreviations(_ teams: [PolymarketTeam], _ abbreviations: [String]) -> [PolymarketTeam] {
    abbreviations.compactMap { abbreviation in
      let wanted = normalized(abbreviation)
      return teams.first { $0.abbreviation.map(normalized) == wanted }
    }
  }

  private static func sortByRequestedNames(_ teams: [PolymarketTeam], _ names: [String]) -> [PolymarketTeam] {
    names.compactMap { name in
      let wanted = normalized(name)
      return teams.first { normalized($0.name) == wanted }
    }
  }

  /// Team names overlap across leagues and the league is not always known, so this returns one team per requested
  /// name from the single league that covers the most of them (the first such league wins ties).
  private static func filterFetchedTeams(_ teams: [PolymarketTeam], _ names: [String]) -> [PolymarketTeam] {
    var leagues: [(league: String, teams: [PolymarketTeam])] = []
    for team in teams {
      if let index = leagues.firstIndex(where: { $0.league == team.league }) {
        leagues[index].teams.append(team)
      } else {
        leagues.append((team.league, [team]))
      }
    }
    let requested = names.map(normalized)
    var bestLeague = teams[0].league
    var bestCoverage = 0
    for entry in leagues {
      let available = Set(entry.teams.map { normalized($0.name) })
      let coverage = requested.filter { available.contains($0) }.count
      if coverage > bestCoverage {
        bestCoverage = coverage
        bestLeague = entry.league
      }
    }
    let bestTeams = leagues.first { $0.league == bestLeague }?.teams ?? []
    return sortByRequestedNames(bestTeams, names)
  }

  /// GET on the Gamma API with URLSearchParams-style encoding (`&` and `+` inside names must be escaped).
  private static func get<T: Decodable>(_ type: T.Type, path: String, query: [(String, String)]) async -> T? {
    var components = URLComponents()
    components.scheme = "https"
    components.host = "gamma-api.polymarket.com"
    components.path = path
    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
    func encode(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value }
    if !query.isEmpty {
      components.percentEncodedQuery = query.map { "\(encode($0.0))=\(encode($0.1))" }.joined(separator: "&")
    }
    guard let url = components.url else { return nil }
    var request = URLRequest(url: url)
    request.timeoutInterval = 15
    guard let (data, response) = try? await URLSession.shared.data(for: request),
          let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
    return try? JSONDecoder().decode(type, from: data)
  }
}

enum PolymarketWalletCache {
  private static let name = "polymarket-wallet"
  private static let version = 1
  private static let maxAge: TimeInterval = 7 * 24 * 60 * 60

  static func load(owner: String) -> String? {
    WalletDataCache.load(String.self, name: name, address: owner, version: version, maxAge: maxAge)
  }

  static func save(_ wallet: String, owner: String) {
    WalletDataCache.save(wallet, name: name, address: owner, version: version)
  }

  static func removeWallet(owner: String) throws {
    guard let proxy = WalletDataCache.load(String.self, name: name, address: owner, version: version) else { return }
    try WalletDataCache.removeWallet(address: proxy)
  }
}

@MainActor @Observable final class PolymarketStore {
  static let sharedWallet = PolymarketStore()

  private struct BalanceChange {
    var delta: Decimal
    var pending: Bool
    var updatedAt: Date
  }
  private var balanceChanges: [String: [UUID: BalanceChange]] = [:]
  private var balanceRevision: [String: UUID] = [:]
  private(set) var event: PolymarketEvent?
  private(set) var isLoading = false
  private(set) var error: String?
  private var requestID = UUID()
  private(set) var walletAddress: String?
  private var fetchedCollateralBalance: Decimal?
  var collateralBalance: Decimal? {
    guard let fetchedCollateralBalance else { return nil }
    guard let walletAddress else { return fetchedCollateralBalance }
    let changes = balanceChanges[walletAddress.lowercased()]?.values.reduce(Decimal.zero) { $0 + $1.delta } ?? 0
    return max(0, fetchedCollateralBalance + changes + PolymarketPositionUpdates.shared.balanceCredit(proxy: walletAddress))
  }
  private var walletRequestID = UUID()
  /// Teams of the loaded game event in away-then-home order; nil for non-game events, while loading, or when the lookup failed.
  private(set) var teams: [PolymarketTeam]?
  /// Event image accent, falling back to the seeded color when the image is unavailable or unsuitable.
  private(set) var eventColor: PolymarketThemeColor?
  private var teamsRequestID = UUID()
  private var walletOwner: String?

  init() {
    if let owner = WalletDataCache.selectedAddress { restoreWallet(owner: owner) }
  }

  func restoreWallet(owner: String) {
    guard walletOwner?.caseInsensitiveCompare(owner) != .orderedSame else { return }
    walletRequestID = UUID()
    walletOwner = owner
    walletAddress = PolymarketWalletCache.load(owner: owner)
    fetchedCollateralBalance = walletAddress.flatMap { WalletDataCache.load(Decimal.self, name: "polymarket-balance", address: $0, version: 1) }
  }

  func clearWallet() {
    walletRequestID = UUID()
    walletOwner = nil
    walletAddress = nil
    fetchedCollateralBalance = nil
  }

  func beginBuyBalance(proxy: String, debit: Decimal) -> UUID {
    let key = proxy.lowercased()
    let id = UUID()
    balanceChanges[key, default: [:]][id] = BalanceChange(delta: -debit, pending: true, updatedAt: Date())
    balanceRevision[key] = UUID()
    return id
  }

  func applyBuyBalance(proxy: String, id: UUID, debit: Decimal) {
    let key = proxy.lowercased()
    guard var change = balanceChanges[key]?[id], change.pending else { return }
    change.delta = -debit
    change.updatedAt = Date()
    balanceChanges[key]?[id] = change
    balanceRevision[key] = UUID()
  }

  func finishBuyBalance(proxy: String, id: UUID, adjustment: Decimal?) {
    let key = proxy.lowercased()
    guard var change = balanceChanges[key]?[id] else { return }
    if let adjustment {
      change.delta += adjustment
      change.pending = false
      change.updatedAt = Date()
      balanceChanges[key]?[id] = change
    } else {
      balanceChanges[key]?.removeValue(forKey: id)
      if balanceChanges[key]?.isEmpty == true { balanceChanges.removeValue(forKey: key) }
    }
    balanceRevision[key] = UUID()
  }

  private func applyBalanceRead(_ balance: Decimal, proxy: String, revision: UUID?) -> Bool {
    let key = proxy.lowercased()
    guard balanceRevision[key] == revision else { return false }
    if let changes = balanceChanges[key], changes.values.contains(where: \.pending),
       changes.values.contains(where: { Date().timeIntervalSince($0.updatedAt) < 120 }) { return false }
    balanceChanges.removeValue(forKey: key)
    fetchedCollateralBalance = balance
    WalletDataCache.save(balance, name: "polymarket-balance", address: proxy, version: 1)
    return true
  }

  func loadWallet(owner: String) async {
    let requestID = UUID()
    walletRequestID = requestID
    restoreWallet(owner: owner)
    walletRequestID = requestID
    do {
      let address = try await Self.resolveWallet(owner: owner)
      guard walletRequestID == requestID else { return }
      if walletAddress?.caseInsensitiveCompare(address) != .orderedSame {
        walletAddress = address
        fetchedCollateralBalance = WalletDataCache.load(Decimal.self, name: "polymarket-balance", address: address, version: 1)
      }
      PolymarketWalletCache.save(address, owner: owner)
      let settledOperations = PolymarketPositionUpdates.shared.settledBalanceOperations(proxy: address)
      let revision = balanceRevision[address.lowercased()]
      let balance = try await PolymarketWithdrawalBalance.available(of: address)
      guard walletRequestID == requestID else { return }
      if applyBalanceRead(balance, proxy: address, revision: revision) {
        PolymarketPositionUpdates.shared.reconcileBalance(proxy: address, operations: settledOperations)
      }
    } catch {
      guard walletRequestID == requestID else { return }
      self.error = error.localizedDescription
    }
  }

  // withdrawalConfig.ts:88–93,126–133: force a balance read for the submitting proxy after confirmation.
  func refreshWithdrawalBalance(proxyAddress: String) async {
    do {
      let settledOperations = PolymarketPositionUpdates.shared.settledBalanceOperations(proxy: proxyAddress)
      let revision = balanceRevision[proxyAddress.lowercased()]
      let balance = try await PolymarketWithdrawalBalance.available(of: proxyAddress)
      guard walletAddress?.caseInsensitiveCompare(proxyAddress) == .orderedSame else { return }
      if applyBalanceRead(balance, proxy: proxyAddress, revision: revision) {
        PolymarketPositionUpdates.shared.reconcileBalance(proxy: proxyAddress, operations: settledOperations)
      }
    } catch {
      guard walletAddress?.caseInsensitiveCompare(proxyAddress) == .orderedSame else { return }
      self.error = error.localizedDescription
    }
  }


  private static func resolveWallet(owner: String) async throws -> String {
    guard AddressValidation.looksLikeAddress(owner), let ownerData = Data(hexString: String(owner.dropFirst(2))), ownerData.count == 20 else { throw URLError(.badURL) }
    let safeFactory = Data(hexString: String(PolymarketConfig.safeFactory.dropFirst(2)))!
    let depositFactory = Data(hexString: String(PolymarketConfig.depositWalletFactory.dropFirst(2)))!
    let paddedOwner = Data(repeating: 0, count: 12) + ownerData
    let safeSalt = Hash.keccak256(data: paddedOwner)
    let safe = create2(factory: safeFactory, salt: safeSalt, codeHash: Data(hexString: "2bce2127ff07fb632d16c8347c4ebf501f4841168bed00d9e6ef715ddb6fcecf")!)
    if try await deployed(safe) { return safe }
    let args = Data(repeating: 0, count: 12) + depositFactory + paddedOwner
    let salt = Hash.keccak256(data: args)
    let implementation = Data(hexString: String(PolymarketConfig.depositWalletImplementation.dropFirst(2)))!
    let uupsCode = Data(hexString: "61007d3d8160233d3973")! + implementation + Data(hexString: "6009")!
      + Data(hexString: "5155f3363d3d373d3d363d7f360894a13ba1a3210667c828492db98dca3e2076")!
      + Data(hexString: "cc3735a920a3ca505d382bbc545af43d6000803e6038573d6000fd5b3d6000f3")! + args
    let uups = create2(factory: depositFactory, salt: salt, codeHash: Hash.keccak256(data: uupsCode))
    let rpc = EthereumRPC(endpoint: URL(string: "https://polygon-bor-rpc.publicnode.com")!)
    let beaconResult = try await rpc.ethCall(to: "0x" + depositFactory.hexString, data: "0x49493a4d")
    guard beaconResult.hasPrefix("0x"), let beaconData = Data(hexString: String(beaconResult.dropFirst(2))), beaconData.count >= 20 else { throw URLError(.cannotParseResponse) }
    let beacon = Data(beaconData.suffix(20))
    if beacon.allSatisfy({ $0 == 0 }) { return uups }
    if try await deployed(uups) { return uups }
    let code = Data(hexString: "6100923d8160233d3973")! + beacon
      + Data(hexString: "60195155f3363d3d373d3d363d602036600436635c60da")!
      + Data(hexString: "1b60e01b36527fa3f0ad74e5423aebfd80d3ef4346578335a9a72aeaee59ff6c")!
      + Data(hexString: "b3582b35133d50545afa5036515af43d6000803e604d573d6000fd5b3d6000f3")! + args
    return create2(factory: depositFactory, salt: salt, codeHash: Hash.keccak256(data: code))
  }

  private static func create2(factory: Data, salt: Data, codeHash: Data) -> String {
    let hash = Hash.keccak256(data: Data([0xff]) + factory + salt + codeHash)
    return "0x" + Data(hash.suffix(20)).hexString
  }

  private static func deployed(_ address: String) async throws -> Bool {
    let url = URL(string: "https://polygon-bor-rpc.publicnode.com")!
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": "eth_getCode", "params": [address, "latest"]])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let code = object["result"] as? String else { throw URLError(.badServerResponse) }
    return code != "0x"
  }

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
      // fetchPolymarketEvent: game events resolve their teams before the event is published (`if (event.gameId)`).
      var teams: [PolymarketTeam]?
      if event.hasGame { teams = await PolymarketTeamsAPI.fetchTeams(for: event) }
      let color = await PolymarketRedeemImageColor.card(url: (event.image ?? event.icon).flatMap(URL.init(string:)))
      guard self.requestID == requestID else { return }
      self.event = event
      self.teams = teams
      eventColor = color ?? PolymarketTeamColors.colorBySeed(event.id)
      isLoading = false
    } catch {
      guard self.requestID == requestID else { return }
      self.event = nil
      self.teams = nil
      eventColor = nil
      self.error = error.localizedDescription
      isLoading = false
    }
  }

  /// Fetches the teams of a game event that was not loaded through `load(eventId:)` (for example one decoded from a
  /// browse list) and publishes them as `teams`. Non-game events and failed lookups leave `teams` nil, like RN.
  func loadTeams(for event: PolymarketEvent) async {
    let requestID = UUID()
    teamsRequestID = requestID
    teams = nil
    guard event.hasGame else { return }
    let fetched = await PolymarketTeamsAPI.fetchTeams(for: event)
    guard teamsRequestID == requestID else { return }
    teams = fetched
  }

  /// The selected-outcome accent for `outcomeIndex` of `market` in both color modes (light and dark), using this
  /// store's teams. See `PolymarketTeamColors.selectedOutcomeColors`.
  func outcomeAccent(market: PolymarketMarket, outcomeIndex: Int) -> PolymarketThemeColor {
    PolymarketTeamColors.selectedOutcomeColors(market: market, outcomeIndex: outcomeIndex, teams: teams)
  }

  /// getMarketColors for `market` against the loaded event's color.
  func marketColors(for market: PolymarketMarket) -> (color: PolymarketThemeColor, secondaryColor: PolymarketThemeColor?) {
    PolymarketTeamColors.marketColors(market: market, eventColor: eventColor ?? PolymarketTeamColors.colorBySeed(event?.id ?? ""))
  }
}
