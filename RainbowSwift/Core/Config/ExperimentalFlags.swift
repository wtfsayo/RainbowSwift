import Foundation
import Observation

extension Preference where Value == String? {
  static var remoteConfigVersion: Self { Self(key: "remoteConfig.version", defaultValue: nil) }
  static var remoteConfigETag: Self { Self(key: "remoteConfig.etag", defaultValue: nil) }
  static var remoteConfigTemplateVersion: Self { Self(key: "remoteConfig.templateVersion", defaultValue: nil) }
}

extension Preference where Value == Data? {
  static var remoteConfigInstallation: Self { Self(key: "remoteConfig.installation", defaultValue: nil) }
}

extension Preference where Value == [String: String]? {
  static var remoteConfigEntries: Self { Self(key: "remoteConfig.entries", defaultValue: nil) }
}

extension Preference where Value == Double {
  static var remoteConfigLastFetch: Self { Self(key: "remoteConfig.lastFetch", defaultValue: 0) }
}

extension Preference where Value == Bool {
  static func experimental(_ flag: ExperimentalFlags.Flag) -> Self {
    Self(key: flag.key, defaultValue: flag.defaultValue)
  }
}

enum ExperimentalFlags {
  enum Flag: String, CaseIterable, Identifiable {
    case hardwareWallets = "Hardware Wallets", l2Transactions = "L2 Transactions", languageSettings = "languageSettings"
    case notifications = "Notifications", profiles = "ENS Profiles", reviewAndroid = "reviewAndroid"
    case opRewards = "$OP Rewards", defiPositions = "Defi Positions", dappBrowser = "Dapp Browser"
    case degenMode = "Degen Mode", featuredResults = "Featured Results", claimables = "Claimables"
    case nftsEnabled = "Nfts Enabled", performanceToast = "Performance Toast", rainbowCoinEffect = "Rainbow Coin Effect"
    case princeOfTheHill = "Prince of the Hill", lazyTabs = "Lazy Tabs", sideDrawer = "Side Drawer"
    case candlestickCharts = "Candlestick Charts", candlestickDataMonitor = "Candlestick Data Monitor"
    case rainbowToasts = "Rainbow Toasts", perps = "Perps", defiPositionsThresholdFilter = "DeFi Minimum Value Filter"
    case polymarket = "Polymarket", cash = "Cash", cashBalance = "Cash Balance"
    case rnbwRewards = "RNBW Rewards", rnbwMembership = "RNBW Membership", delegation = "7702 Delegation"
    case goRelayBackend = "Go Relay Backend", solana = "Solana", spotPnl = "Spot P&L"
    case topHolders = "Top Holders", tokenSearchV2 = "Token Search V2"

    var id: String { rawValue }
    var key: String { "experimental.\(rawValue)" }
    var visible: Bool { self != .reviewAndroid }
    var needsRestart: Bool { [.l2Transactions, .notifications, .lazyTabs, .sideDrawer, .goRelayBackend].contains(self) }
    var defaultValue: Bool {
      switch self {
      case .hardwareWallets, .l2Transactions, .languageSettings, .notifications, .profiles,
           .defiPositions, .defiPositionsThresholdFilter, .goRelayBackend: true
      // RN features/config/constants/experimental.ts enables these defaults in tests.
      case .dappBrowser, .nftsEnabled: AppEnvironment.isTest
      case .candlestickCharts: !AppEnvironment.isStoreInstall
      default: false
      }
    }
  }

  static func isOn(_ flag: Flag) -> Bool {
    Preference<Bool>.experimental(flag).value
  }

  static func set(_ flag: Flag, to value: Bool) {
    Preference<Bool>.experimental(flag).set(value)
  }
}

@Observable
final class RemoteConfigStore {
  static let shared = RemoteConfigStore()
  private var values: [String: Any]
  @ObservationIgnored private let valuesLock = NSRecursiveLock()
  private let defaults = RemoteConfigStore.defaultValues()
  private let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "").filter(\.isNumber)
  @ObservationIgnored private var fetchTask: Task<Void, Never>?

  private init() {
    values = Self.defaultValues()
    // RN stores/remoteConfig.ts isolates test configuration from persisted values.
    if !AppEnvironment.isTest,
       Preference<String?>.remoteConfigVersion.value == version,
       Date().timeIntervalSince1970 - Preference<Double>.remoteConfigLastFetch.value < 604800,
       let entries = Preference<[String: String]?>.remoteConfigEntries.value {
      activate(entries)
    } else if !AppEnvironment.isTest {
      Preference<String?>.remoteConfigETag.remove()
      Preference<Double>.remoteConfigLastFetch.remove()
    }
  }

  func value(_ key: String) -> Any? { valuesLock.withLock { values[key] } }
  func bool(_ key: String) -> Bool { value(key) as? Bool ?? false }

  @MainActor func run() async {
    // RN stores/remoteConfig.ts does not fetch remote configuration in tests.
    guard !AppEnvironment.isTest else { return }
    await refresh()
    async let updates: Void = listenForUpdates()
    while !Task.isCancelled {
      // RN remoteConfig.ts:314-316 marks configuration stale after ten minutes.
      await refresh()
      do { try await Task.sleep(for: .seconds(600)) } catch { break }
    }
    _ = await updates
  }

  @MainActor private func listenForUpdates() async {
    var failures = 0
    while !Task.isCancelled {
      do {
        try await FirebaseConfigClient.listen { targetVersion in
          for _ in 0..<3 {
            // RN Firebase iOS RCNConfigRealtime.m:491-493 randomizes this fetch by 0–3 seconds.
            do { try await Task.sleep(for: .seconds(Int.random(in: 0...3))) } catch { return }
            await self.refresh(force: true)
            let current = Int64(Preference<String?>.remoteConfigTemplateVersion.value ?? "") ?? 0
            if current >= targetVersion { break }
          }
        }
        failures = 0
      } catch {
        guard !Task.isCancelled else { return }
        NSLog("Remote Config realtime connection failed: %@", String(describing: error))
        failures += 1
      }
      // RN Firebase iOS RCNConfigRealtime.m:387-392 and RCNConfigSettings.m:32-33 back off reconnects.
      let base = min(120 * (1 << min(max(failures - 1, 0), 7)), 15360)
      do { try await Task.sleep(for: .seconds(Int.random(in: (base / 2)...(base + base / 2)))) } catch { return }
    }
  }

  @MainActor private func refresh(force: Bool = false) async {
    while let current = fetchTask {
      guard force else { return }
      await current.value
      guard !Task.isCancelled else { return }
    }
    guard force || Date().timeIntervalSince1970 - Preference<Double>.remoteConfigLastFetch.value >= 120 else { return }
    let task = Task { @MainActor in
      await performRefresh()
      fetchTask = nil
    }
    fetchTask = task
    await task.value
  }

  @MainActor private func performRefresh() async {
    for attempt in 0...3 {
      do {
        let entries = try await FirebaseConfigClient.fetch()
        if let entries {
          activate(entries)
          Preference<[String: String]?>.remoteConfigEntries.set(entries)
          Preference<String?>.remoteConfigVersion.set(version)
        }
        Preference<Double>.remoteConfigLastFetch.set(Date().timeIntervalSince1970)
        return
      } catch {
        NSLog("Remote Config fetch failed: %@", String(describing: error))
        if attempt < 3 {
          // RN remoteConfig.ts:300 uses capped exponential retry delays.
          do { try await Task.sleep(for: .seconds(attempt == 0 ? 1 : min(1 << (attempt + 1), 30))) } catch { return }
        }
      }
    }
  }

  private func activate(_ entries: [String: String]) {
    var updated = defaults
    for (key, fallback) in defaults {
      guard let raw = entries[key] else { continue }
      switch fallback {
      case is Bool:
        updated[key] = ["1", "true", "t", "yes", "y", "on"].contains(raw.lowercased())
      case is Int:
        updated[key] = Double(raw) ?? 0
      case is String:
        updated[key] = raw
      default:
        if let data = raw.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) {
          updated[key] = json
        }
      }
    }
    valuesLock.withLock { values = updated }
  }

  private static func defaultValues() -> [String: Any] {
    let names = ["apechain", "arbitrum", "avalanche", "base", "blast", "bsc", "degen", "gnosis",
                 "gravity", "ink", "linea", "mainnet", "optimism", "polygon", "sanko", "scroll", "zksync", "zora"]
    let ids = [33139, 42161, 43114, 8453, 81457, 56, 666666666, 100, 1625, 57073, 59144, 1, 10, 137, 1996, 534352, 324, 7777777]
    let bips = names.map { $0 == "mainnet" ? 100 : (["bsc", "polygon"].contains($0) ? 200 : 500) }
    #if DEBUG
    let isDev = true
    #else
    let isDev = false
    #endif
    let isStore = AppEnvironment.isStoreInstall
    var config: [String: Any] = [
      "default_slippage_bips": Dictionary(uniqueKeysWithValues: zip(names, bips)),
      "default_slippage_bips_chainId": Dictionary(uniqueKeysWithValues: zip(ids.map(String.init), bips)),
      "perps_feature_card_copy": ["title": L.t("perps.feature_card.title"), "subtitle": L.t("perps.feature_card.subtitle")],
      "rewards_claim_networks": [10], "op_nft_network": "op-mainnet",
      "trace_call_block_number_offset": 20, "cash_pending_view_delay_ms": 30000, "cash_kyc_review_delay_ms": 60000,
      "top_holders_wallet_filter": ["categories": ["NORMIE"], "excludedLabels": ["BOT", "MEV_BOT", "BRIDGE", "DEX"]],
      "candlestick_charts_enabled": !isStore, "rainbow_toasts_enabled": !isStore,
      // RN remoteConfig.ts:237 defaults to IS_DEV; its release test build is not a dev build.
      "dev_section_enabled": isDev && !AppEnvironment.isTest
    ]
    let enabled = ["f2c_enabled", "swagg_enabled", "profiles_enabled", "arbitrum_enabled", "bsc_enabled",
      "polygon_enabled", "optimism_enabled", "zora_enabled", "base_enabled", "op_chains_enabled",
      "avalanche_enabled", "blast_enabled", "degen_enabled", "mainnet_enabled", "goerli_enabled",
      "arbitrum_tx_enabled", "base_tx_enabled", "bsc_tx_enabled", "polygon_tx_enabled", "optimism_tx_enabled",
      "zora_tx_enabled", "op_chains_tx_enabled", "avalanche_tx_enabled", "degen_tx_enabled", "blast_tx_enabled",
      "mainnet_tx_enabled", "goerli_tx_enabled", "base_swaps_enabled", "blast_swaps_enabled", "rpc_proxy_enabled",
      "dapp_browser", "rewards_enabled", "degen_mode", "featured_results", "claimables", "nfts_enabled",
      "discover_enabled", "perps_enabled", "polymarket_enabled", "cash_signup_enabled", "sponsored_sends_enabled",
      "sponsored_swaps_enabled", "sponsored_perps_deposits_enabled", "sponsored_polymarket_deposits_enabled",
      "sponsored_rnbw_unstaking_enabled", "discover_placements_enabled", "go_relay_backend_enabled"]
    let disabled = ["image_cdn_enabled", "op_rewards_enabled", "idfa_check_enabled", "prince_of_the_hill_enabled",
      "cash_enabled", "cash_balance_enabled", "rnbw_rewards_enabled", "rnbw_membership_enabled", "delegation_enabled",
      "solana_enabled", "spot_pnl_enabled", "top_holders_enabled", "token_search_v2_enabled"]
    for key in enabled { config[key] = true }
    for key in disabled { config[key] = false }
    return config
  }
}

private enum FirebaseConfigClient {
  private struct Installation: Codable {
    struct Auth: Codable { let token: String; let expiresIn: String }
    let fid: String
    let refreshToken: String
    let authToken: Auth
    let expiresAt: Date
  }

  private static func request(_ url: URL, body: [String: Any], headers: [String: String] = [:]) async throws -> (Data, HTTPURLResponse) {
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(Env.googleServiceAPIKey, forHTTPHeaderField: "x-goog-api-key")
    if let bundle = Bundle.main.bundleIdentifier { request.setValue(bundle, forHTTPHeaderField: "X-Ios-Bundle-Identifier") }
    for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      throw URLError(.badServerResponse)
    }
    return (data, http)
  }

  static func fetch() async throws -> [String: String]? {
    guard !Env.googleServiceAPIKey.isEmpty else { throw URLError(.userAuthenticationRequired) }
    var installation = Preference<Data?>.remoteConfigInstallation.value.flatMap { try? JSONDecoder().decode(Installation.self, from: $0) }
    if installation == nil || installation!.expiresAt <= Date().addingTimeInterval(60) {
      let fid = installation?.fid ?? makeFID()
      let base = "https://firebaseinstallations.googleapis.com/v1/projects/\(Env.firebaseProjectID)/installations"
      let body: [String: Any]
      let url: URL
      let headers: [String: String]
      if let existing = installation {
        url = URL(string: "\(base)/\(fid)/authTokens:generate")!
        body = ["installation": ["sdkVersion": "i:10.0.0", "appId": Env.firebaseAppID]]
        headers = ["Authorization": "FIS_v2 \(existing.refreshToken)"]
      } else {
        url = URL(string: base)!
        body = ["fid": fid, "appId": Env.firebaseAppID, "authVersion": "FIS_v2", "sdkVersion": "i:10.0.0"]
        headers = [:]
      }
      let (data, _) = try await request(url, body: body, headers: headers)
      guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw URLError(.cannotParseResponse) }
      let auth = (json["authToken"] as? [String: Any]) ?? json
      guard let token = auth["token"] as? String, let expires = auth["expiresIn"] as? String,
            let seconds = Double(expires.trimmingCharacters(in: CharacterSet(charactersIn: "s"))),
            let refresh = (json["refreshToken"] as? String) ?? installation?.refreshToken else { throw URLError(.cannotParseResponse) }
      installation = Installation(fid: (json["fid"] as? String) ?? fid, refreshToken: refresh,
                                  authToken: .init(token: token, expiresIn: expires), expiresAt: Date().addingTimeInterval(seconds))
      Preference<Data?>.remoteConfigInstallation.set(try JSONEncoder().encode(installation))
    }
    guard let installation else { throw URLError(.cannotParseResponse) }
    var components = URLComponents(string: "https://firebaseremoteconfig.googleapis.com/v1/projects/\(Env.firebaseSenderID)/namespaces/firebase:fetch")!
    components.queryItems = [URLQueryItem(name: "key", value: Env.googleServiceAPIKey)]
    var headers = ["X-Goog-Firebase-Installations-Auth": installation.authToken.token]
    if let etag = Preference<String?>.remoteConfigETag.value { headers["If-None-Match"] = etag }
    let (data, response) = try await request(components.url!, body: [
      "appInstanceId": installation.fid, "appId": Env.firebaseAppID, "appInstanceIdToken": installation.authToken.token,
      "languageCode": Locale.current.identifier, "countryCode": Locale.current.region?.identifier ?? "",
      "timeZone": TimeZone.current.identifier, "appVersion": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
      "appBuild": Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "", "platformVersion": ProcessInfo.processInfo.operatingSystemVersionString,
      "packageName": Bundle.main.bundleIdentifier ?? "", "sdkVersion": "10.0.0"
    ], headers: headers)
    guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw URLError(.cannotParseResponse) }
    if let template = json["templateVersion"] {
      Preference<String?>.remoteConfigTemplateVersion.set(String(describing: template))
    }
    if (json["state"] as? String) == "NO_CHANGE" { return nil }
    let entries = (json["entries"] as? [String: String]) ?? [:]
    if let etag = response.value(forHTTPHeaderField: "ETag") { Preference<String?>.remoteConfigETag.set(etag) }
    return entries
  }

  static func listen(onUpdate: @escaping @MainActor (Int64) async -> Void) async throws {
    guard let data = Preference<Data?>.remoteConfigInstallation.value,
          let installation = try? JSONDecoder().decode(Installation.self, from: data),
          installation.expiresAt > Date() else { throw URLError(.userAuthenticationRequired) }
    let url = URL(string: "https://firebaseremoteconfigrealtime.googleapis.com/v1/projects/\(Env.firebaseSenderID)/namespaces/firebase:streamFetchInvalidations")!
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.timeoutInterval = 3600
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("true", forHTTPHeaderField: "X-Accept-Response-Streaming")
    request.setValue(Env.googleServiceAPIKey, forHTTPHeaderField: "X-Goog-Api-Key")
    request.setValue(installation.authToken.token, forHTTPHeaderField: "X-Goog-Firebase-Installations-Auth")
    if let bundle = Bundle.main.bundleIdentifier { request.setValue(bundle, forHTTPHeaderField: "X-Ios-Bundle-Identifier") }
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "project": Env.firebaseSenderID, "namespace": "firebase",
      "lastKnownVersionNumber": Preference<String?>.remoteConfigTemplateVersion.value ?? "0",
      "appId": Env.firebaseAppID, "appInstanceId": installation.fid, "sdkVersion": "10.0.0"
    ])
    let (bytes, response) = try await URLSession.shared.bytes(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
    var message = ""
    for try await line in bytes.lines {
      try Task.checkCancellation()
      message += line
      guard line.contains("}") else { continue }
      defer { message = "" }
      guard let first = message.firstIndex(of: "{"), let last = message.lastIndex(of: "}"),
            let data = String(message[first...last]).data(using: .utf8),
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw URLError(.cannotParseResponse) }
      if (json["featureDisabled"] as? Bool) == true { throw URLError(.cannotConnectToHost) }
      if let version = json["latestTemplateVersionNumber"],
         let latest = Int64(String(describing: version)),
         latest > (Int64(Preference<String?>.remoteConfigTemplateVersion.value ?? "") ?? 0) {
        await onUpdate(latest)
      }
    }
  }

  private static func makeFID() -> String {
    var uuid = UUID().uuid
    var bytes = withUnsafeBytes(of: &uuid) { Array($0) }
    bytes[0] = 0x70 | (bytes[0] & 0x0f)
    bytes.append(UInt8.random(in: 0...255))
    return String(Data(bytes).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").prefix(22))
  }
}
