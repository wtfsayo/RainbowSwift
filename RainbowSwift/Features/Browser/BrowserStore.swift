// Port of src/features/dapp-browser/stores/browserStore.ts
import Foundation
import Observation
import UIKit
import WebKit
import OSLog

extension Preference where Value == Data? {
  static var browserOpenTabs: Self { Self(key: "browserOpenTabs", defaultValue: nil) }
  static var browserFavorites: Self { Self(key: "browserFavorites", defaultValue: nil) }
  static var browserRecents: Self { Self(key: "browserRecents", defaultValue: nil) }
}

extension Preference where Value == Double {
  static var browserScreenshotLastCleanup: Self { Self(key: "browserScreenshotLastCleanup", defaultValue: 0) }
}


enum BrowserSearch {
  static func url(for query: String) -> URL? {
    var components = URLComponents(string: "https://www.google.com/search")!
    components.queryItems = [URLQueryItem(name: "q", value: query)]
    return components.url
  }
  static func isSearch(_ url: URL) -> Bool {
    url.host == "www.google.com" && url.path == "/search"
  }
}

enum BrowserIdentity {
  static func favoriteName(_ formatted: String, fallback: String) -> String {
    let parts = formatted.components(separatedBy: ".")
    let index: Int
    if parts.count > 2 && parts[parts.count - 2].count <= 2 { index = parts.count - 3 }
    else if parts.count >= 2 { index = parts.count - 2 }
    else { return fallback }
    let name = parts[index]
    return name.prefix(1).uppercased() + name.dropFirst()
  }

  static func favoriteName(for url: String) -> String {
    var formatted = url
    if let host = URL(string: url)?.host {
      formatted = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    } else if formatted.hasSuffix("/") {
      formatted.removeLast()
    }
    return favoriteName(formatted, fallback: url)
  }

  static func favorite(for url: URL, favicon: String?) -> BrowserSite {
    let host = url.host ?? url.absoluteString
    let formatted = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    return BrowserSite(name: favoriteName(formatted, fallback: formatted), url: formatted,
      image: favicon ?? "https://\(formatted)/apple-touch-icon.png")
  }

  static func standardizedFavoriteURL(_ url: String, stripPath: Bool = false) -> String {
    var value = url.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.hasPrefix("https://") { value.removeFirst(8) }
    else if value.hasPrefix("http://") { value.removeFirst(7) }
    if value.hasPrefix("www.") { value.removeFirst(4) }
    if value.hasSuffix("/") { value.removeLast() }
    if let query = value.firstIndex(of: "?") { value = String(value[..<query]) }
    if stripPath, let slash = value.firstIndex(of: "/") { value = String(value[..<slash]) }
    return value
  }
}

struct BrowserSite: Codable, Identifiable, Hashable {
  var name: String
  var url: String
  var image: String?
  var id: String { url }
}

struct BrowserFeaturedResult: Codable {
  struct CTA: Codable { let href: String }
  let id: String
  let impressionId: String
  let placementSlug: String
  let title: String
  let description: String
  let imageUrl: String?
  let ctas: [CTA]?
}

struct SavedBrowserTab: Codable, Equatable {
  var id: UUID? = nil
  let url: String?
  let isHome: Bool
  var screenshot: String? = nil
  var title: String? = nil
  var favicon: String? = nil
  var screenshotURL: String? = nil
  var screenshotDate: Date? = nil
}

struct SavedBrowserSession: Codable, Equatable {
  let tabs: [SavedBrowserTab]
  let activeIndex: Int
}
@Observable
final class BrowserTab: Identifiable {
  var id = UUID()
  let webView: WKWebView
  var isHome = true
  var title = ""
  var url: URL?
  var canGoBack = false
  var canGoForward = false
  var isLoading = false
  var progress: Double = 0
  var favicon: String?
  var screenshot: UIImage?
  var error: String?
  var toolbarCollapsed = false

  init() {
    let configuration = WKWebViewConfiguration()
    configuration.allowsInlineMediaPlayback = true
    configuration.applicationNameForUserAgent = "Rainbow"
    DappProvider.shared.install(on: configuration)
    webView = WKWebView(frame: .zero, configuration: configuration)
    webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4.1 Mobile/15E148 Safari/604.1"
    DappProvider.shared.register(webView)
  }
}

@Observable
final class BrowserStore {
  static let shared = BrowserStore()
  var tabs: [BrowserTab]
  var activeID: UUID
  var favorites: [BrowserSite] { didSet { save(favorites, preference: .browserFavorites) } }
  var recents: [BrowserSite] { didSet { save(recents, preference: .browserRecents) } }
  var trending: [BrowserSite] = []
  var searchableApps: [BrowserSite] = []
  private(set) var searchableAppsError: String?
  private(set) var featuredError: String?
  private(set) var trendingError: String?
  var featured: BrowserFeaturedResult?
  let requestQueue = DappProvider.shared.queue
  var requestedURL: URL?
  private(set) var restored = false
  private var screenshotPaths: [UUID: String] = [:]
  private(set) var screenshotURLs: [UUID: String] = [:]
  private(set) var screenshotDates: [UUID: Date] = [:]

  init() {
    let tab = BrowserTab()
    tabs = [tab]
    activeID = tab.id
    favorites = Self.load(.browserFavorites)
    recents = Self.load(.browserRecents)
    trending = WalletDataCache.load([BrowserSite].self, name: "trending-dapps-day", address: "global", version: 2, maxAge: 4 * 7 * 24 * 60 * 60) ?? []
    if let address = WalletDataCache.selectedAddress {
      featured = WalletDataCache.load(BrowserFeaturedResult.self, name: "featured-results-dapp-browser-us", address: address, version: 2, maxAge: 4 * 7 * 24 * 60 * 60)
    }
  }

  var active: BrowserTab { tabs.first(where: { $0.id == activeID }) ?? tabs[0] }

  var savedSession: SavedBrowserSession {
    SavedBrowserSession(
      tabs: tabs.map { SavedBrowserTab(id: $0.id, url: $0.url?.absoluteString, isHome: $0.isHome,
        screenshot: screenshotPaths[$0.id], title: $0.title, favicon: $0.favicon,
        screenshotURL: screenshotURLs[$0.id], screenshotDate: screenshotDates[$0.id]) },
      activeIndex: tabs.firstIndex(where: { $0.id == activeID }) ?? 0
    )
  }

  func saveSession() {
    guard restored else { return }
    do { Preference<Data?>.browserOpenTabs.set(try JSONEncoder().encode(savedSession)) }
    catch { Logger(subsystem: "Rainbow", category: "Browser").error("Failed to save browser session: \(error.localizedDescription, privacy: .public)") }
  }

  func restoreTabs() {
    guard !restored else { return }
    defer { restored = true }
    guard let data = Preference<Data?>.browserOpenTabs.value,
          let session = try? JSONDecoder().decode(SavedBrowserSession.self, from: data),
          !session.tabs.isEmpty else { return }
    for (index, saved) in session.tabs.enumerated() {
      if index > 0 { newTab() }
      if !saved.isHome, let url = saved.url { open(url) }
      let tab = active
      if let id = saved.id { tab.id = id; activeID = id }
      tab.title = saved.title ?? ""
      tab.favicon = saved.favicon
      if let name = saved.screenshot, saved.screenshotURL == saved.url {
        tab.screenshot = UIImage(contentsOfFile: Self.screenshotDirectory.appendingPathComponent(name).path)
        if tab.screenshot != nil {
          screenshotPaths[tab.id] = name
          screenshotURLs[tab.id] = saved.screenshotURL
          screenshotDates[tab.id] = saved.screenshotDate
        }
      }
    }
    activeID = tabs[min(max(session.activeIndex, 0), tabs.count - 1)].id
  }

  private static var screenshotDirectory: URL {
    FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("BrowserScreenshots", isDirectory: true)
  }

  func captureScreenshotIfNeeded(_ tab: BrowserTab) {
    guard !tab.isHome, !tab.isLoading,
          tab.screenshot == nil || screenshotURLs[tab.id] != tab.url?.absoluteString ||
            Date().timeIntervalSince(screenshotDates[tab.id] ?? .distantPast) >= 60 else { return }
    captureScreenshot(tab)
  }

  func captureScreenshot(_ tab: BrowserTab) {
    guard !tab.isHome, let url = tab.url?.absoluteString else { return }
    tab.webView.takeSnapshot(with: nil) { image, _ in
      guard let image, tab.url?.absoluteString == url, !tab.isHome,
            self.tabs.contains(where: { $0.id == tab.id }),
            let data = image.jpegData(compressionQuality: 0.8) else { return }
      do {
        try FileManager.default.createDirectory(at: Self.screenshotDirectory, withIntermediateDirectories: true)
        let oldName = self.screenshotPaths[tab.id]
        let name = "screenshot-\(UUID().uuidString).jpg"
        try data.write(to: Self.screenshotDirectory.appendingPathComponent(name), options: .atomic)
        tab.screenshot = image
        self.screenshotPaths[tab.id] = name
        self.screenshotURLs[tab.id] = url
        self.screenshotDates[tab.id] = Date()
        if let oldName { try? FileManager.default.removeItem(at: Self.screenshotDirectory.appendingPathComponent(oldName)) }
      } catch {
        tab.screenshot = image
      }
    }
  }

  func pruneScreenshots() {
    for tab in tabs {
      guard let name = screenshotPaths[tab.id], screenshotURLs[tab.id] != tab.url?.absoluteString || tab.isHome else { continue }
      do { try FileManager.default.removeItem(at: Self.screenshotDirectory.appendingPathComponent(name)) }
      catch { Logger(subsystem: "Rainbow", category: "Browser").error("Failed to remove screenshot: \(error.localizedDescription, privacy: .public)"); continue }
      screenshotPaths.removeValue(forKey: tab.id)
      screenshotURLs.removeValue(forKey: tab.id)
      screenshotDates.removeValue(forKey: tab.id)
      tab.screenshot = nil
    }
    guard Date().timeIntervalSince1970 - Preference<Double>.browserScreenshotLastCleanup.value >= 86400,
          FileManager.default.fileExists(atPath: Self.screenshotDirectory.path) else { return }
    do {
      let files = try FileManager.default.contentsOfDirectory(at: Self.screenshotDirectory, includingPropertiesForKeys: nil)
      let retained = Set(screenshotPaths.values)
      for file in files where file.lastPathComponent.hasPrefix("screenshot-") && !retained.contains(file.lastPathComponent) {
        try FileManager.default.removeItem(at: file)
      }
      Preference<Double>.browserScreenshotLastCleanup.set(Date().timeIntervalSince1970)
    } catch { Logger(subsystem: "Rainbow", category: "Browser").error("Screenshot cleanup failed: \(error.localizedDescription, privacy: .public)") }
  }

  func newTab() {
    let tab = BrowserTab()
    tabs.append(tab)
    activeID = tab.id
  }

  func closeTab(_ id: UUID) {
    if let name = screenshotPaths.removeValue(forKey: id) {
      try? FileManager.default.removeItem(at: Self.screenshotDirectory.appendingPathComponent(name))
    }
    screenshotURLs.removeValue(forKey: id)
    screenshotDates.removeValue(forKey: id)
    guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
    tabs.remove(at: index)
    if tabs.isEmpty { newTab() }
    else if activeID == id { activeID = tabs[min(index, tabs.count - 1)].id }
  }

  func open(_ input: String) {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    let url: URL?
    if let direct = URL(string: text), let scheme = direct.scheme?.lowercased(), ["http", "https"].contains(scheme), direct.host != nil {
      url = direct
    } else if !text.contains(where: { $0.isWhitespace }), let candidate = URL(string: "https://" + text),
              let host = candidate.host, host.contains(".") || host == "localhost" {
      url = candidate
    } else {
      url = BrowserSearch.url(for: text)
    }
    guard let resolvedURL = url else { return }
    let targetURL = Self.referralURL(resolvedURL)
    active.isHome = false
    active.error = nil
    active.favicon = nil
    active.screenshot = nil
    active.url = targetURL
    active.webView.load(URLRequest(url: targetURL))
  }

    // RN src/features/dapp-browser/utils/dappReferrals.ts:7-24.
  static func referralURL(_ url: URL) -> URL {
    guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
    let referral: (String, String)?
    switch url.host?.lowercased() {
    case "polymarket.com", "www.polymarket.com": referral = ("r", "rnbw")
    case "app.lighter.xyz", "lighter.xyz", "www.lighter.xyz": referral = ("referral", "7228476M")
    default: referral = nil
    }
    guard let referral, !(components.queryItems ?? []).contains(where: { $0.name == referral.0 }) else { return url }
    components.queryItems = (components.queryItems ?? []) + [URLQueryItem(name: referral.0, value: referral.1)]
    return components.url ?? url
  }

  func record(url: URL, title: String?) {
    guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
    let normalized = Self.normalizedRecentURL(url)
    let site = BrowserSite(name: title.flatMap { $0.isEmpty ? nil : $0 } ?? url.host ?? url.absoluteString, url: normalized, image: nil)
    recents.removeAll { $0.url == site.url }
    recents.insert(site, at: 0)
    if recents.count > 1000 { recents.removeLast(recents.count - 1000) }
  }

  func updateMetadata(url: URL, title: String?, image: String?) {
    guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
    let normalized = Self.normalizedRecentURL(url)
    let site = BrowserSite(name: title.flatMap { $0.isEmpty ? nil : $0 } ?? url.host ?? url.absoluteString, url: normalized, image: image)
    recents.removeAll { $0.url == site.url }
    recents.insert(site, at: 0)
    if recents.count > 1000 { recents.removeLast(recents.count - 1000) }
  }

  private static func normalizedRecentURL(_ url: URL) -> String {
    var value = url.absoluteString
    if value.hasPrefix("https://e.spindlembed.com/v1/redirect?"),
       let redirect = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "redirect_url" })?.value {
      value = redirect.removingPercentEncoding ?? redirect
    }
    if !value.contains("?") && !value.hasSuffix("/") { value += "/" }
    return value
  }

  func search(_ query: String) -> [BrowserSite] {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let text = trimmed.lowercased()
    guard !text.isEmpty else { return [] }
    let queryTokens = Set(text.split(separator: " ").map(String.init))
    let ranked = searchableApps.compactMap { site -> (BrowserSite, Double)? in
      let name = site.name.lowercased().split(separator: " ").joined(separator: " ")
      let nameTokens = name.split(separator: " ").map(String.init)
      let displayURL = (URL(string: site.url)?.host ?? site.url).lowercased()
      let urlTokens = site.url.lowercased().components(separatedBy: CharacterSet(charactersIn: "/?&=.")).filter { !$0.isEmpty }
      let score: Double
      if name.hasPrefix(text) { score = 4 + min(1, Double(text.count) / Double(max(name.count, 1))) }
      else if nameTokens.contains(where: { $0.hasPrefix(text) }) { score = 3 }
      else if urlTokens.contains(where: { $0.hasPrefix(text) }) { score = 2 }
      else if queryTokens.isSubset(of: Set(nameTokens + urlTokens)) { score = 1 }
      else if (queryTokens.count == 1 && text.count >= 3 && displayURL.hasPrefix(text)) || (text.count >= 5 && displayURL.contains(text)) { score = 1 }
      else { return nil }
      return (site, score)
    }
    var results = Array(ranked.sorted { left, right in
      let leftTrending = trending.contains(where: { $0.url == left.0.url })
      let rightTrending = trending.contains(where: { $0.url == right.0.url })
      if leftTrending != rightTrending { return leftTrending }
      if left.1 != right.1 { return left.1 > right.1 }
      return left.0.name.split(separator: " ").count < right.0.name.split(separator: " ").count
    }.prefix(4).map(\.0))
    let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
    if !trimmed.contains(where: { $0.isWhitespace }), let url = URL(string: candidate),
       ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
       let host = url.host, host.contains(".") || host == "localhost",
       !results.contains(where: { (URL(string: $0.url)?.host ?? "").lowercased().hasPrefix(host.lowercased()) }) {
      results.insert(BrowserSite(name: trimmed, url: candidate, image: nil), at: 0)
    }
    return results
  }

  func fetchSearchableApps() async {
    struct Envelope: Decodable {
      struct Payload: Decodable {
        struct DApp: Decodable { let name: String; let url: String; let iconURL: String?; let status: String? }
        let dApps: [DApp?]?
      }
      let data: Payload?
    }
    guard let endpoint = URL(string: Env.metadataGraphQLURL) else { return }
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.httpBody = try? JSONSerialization.data(withJSONObject: [
      "query": "query getdApps { dApps { name url iconURL status } }",
    ])
    do {
      let response: Envelope = try await decodeSuccessfulResponse(request)
      searchableAppsError = nil
      searchableApps = (response.data?.dApps ?? []).compactMap { $0 }
        .filter { $0.status?.lowercased() != "scam" }
        .map { BrowserSite(name: $0.name, url: $0.url, image: $0.iconURL) }
    } catch { searchableAppsError = error.localizedDescription }
  }


  private func favoriteIndex(for url: String) -> Int? {
    let standardized = BrowserIdentity.standardizedFavoriteURL(url)
    if let index = favorites.firstIndex(where: { BrowserIdentity.standardizedFavoriteURL($0.url) == standardized }) { return index }
    let base = BrowserIdentity.standardizedFavoriteURL(url, stripPath: true)
    return favorites.firstIndex { BrowserIdentity.standardizedFavoriteURL($0.url).hasPrefix(base) }
  }

  func isFavorite(_ url: String) -> Bool { favoriteIndex(for: url) != nil }

  func toggleFavorite(_ site: BrowserSite) {
    if let index = favoriteIndex(for: site.url) { favorites.remove(at: index) }
    else { favorites.append(site) }
  }

  func fetchFeatured(address: String) async {
    // RN src/features/dapp-browser/components/Homepage.tsx:105 skips featured results in tests.
    guard !AppEnvironment.isTest, (ExperimentalFlags.isOn(.featuredResults) || RemoteConfigStore.shared.bool("featured_results")),
          let url = URL(string: Env.arcGraphQLURL) else { featured = nil; return }
    featured = WalletDataCache.load(BrowserFeaturedResult.self, name: "featured-results-dapp-browser-us", address: address, version: 2, maxAge: 4 * 7 * 24 * 60 * 60)
    struct Envelope: Decodable {
      struct Payload: Decodable {
        struct Results: Decodable { let items: [BrowserFeaturedResult]? }
        let featuredResults: Results?
      }
      let data: Payload?
    }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(Env.arcGraphQLAPIKey, forHTTPHeaderField: "x-api-key")
    request.httpBody = try? JSONSerialization.data(withJSONObject: [
      "query": "query getFeaturedResults($placementId: String!, $walletAddress: String!, $country: String) { featuredResults(placementId: $placementId, walletAddress: $walletAddress, country: $country) { items { id impressionId placementSlug title description imageUrl ctas { href } } } }",
      "variables": ["placementId": "dapp_browser_card", "walletAddress": address, "country": "US"],
    ])
    do {
      featuredError = nil
      let response: Envelope = try await decodeSuccessfulResponse(request)
      featured = response.data?.featuredResults?.items?.first
      if let featured { WalletDataCache.save(featured, name: "featured-results-dapp-browser-us", address: address, version: 2) }
      else { WalletDataCache.remove(name: "featured-results-dapp-browser-us", address: address) }
      if let featured { await trackFeatured(featured, type: "IMPRESSION") }
    } catch { featuredError = error.localizedDescription }
  }

  func trackFeatured(_ result: BrowserFeaturedResult, type: String) async {
    guard let url = URL(string: Env.arcGraphQLURL) else { return }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(Env.arcGraphQLAPIKey, forHTTPHeaderField: "x-api-key")
    request.httpBody = try? JSONSerialization.data(withJSONObject: [
      "query": "mutation trackFeaturedResult($type: TrackFeaturedResultType!, $placementId: String!, $impressionId: String!, $featuredResultCreativeId: String!) { trackFeaturedResult(type: $type, placementId: $placementId, impressionId: $impressionId, featuredResultCreativeId: $featuredResultCreativeId) { message } }",
      "variables": ["type": type, "placementId": result.placementSlug, "impressionId": result.impressionId, "featuredResultCreativeId": result.id],
    ])
    _ = try? await URLSession.shared.data(for: request)
  }

  func fetchTrending() async {
    struct Envelope: Decodable {
      struct Payload: Decodable {
        struct DApp: Decodable { let name: String; let url: String; let iconURL: String?; let status: String? }
        let dApps: [DApp?]?
      }
      let data: Payload?
    }
    guard let endpoint = URL(string: Env.metadataGraphQLURL) else { return }
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.httpBody = try? JSONSerialization.data(withJSONObject: [
      "query": "query trendingDApps($period: DAppRankingPeriod) { dApps(trending: true, period: $period) { name url iconURL status } }",
      "variables": ["period": "DAY"],
    ])
    do {
      let response: Envelope = try await decodeSuccessfulResponse(request)
      trendingError = nil
      let apps = response.data?.dApps ?? []
      trending = Array(apps.compactMap { $0 }.filter { $0.status?.lowercased() != "scam" }.prefix(8)).map {
        BrowserSite(name: $0.name, url: $0.url, image: $0.iconURL)
      }
      WalletDataCache.save(trending, name: "trending-dapps-day", address: "global", version: 2)
    } catch { trendingError = error.localizedDescription }
  }

  private static func load(_ preference: Preference<Data?>) -> [BrowserSite] {
    guard let data = preference.value else { return [] }
    return (try? JSONDecoder().decode([BrowserSite].self, from: data)) ?? []
  }

  private func save(_ sites: [BrowserSite], preference: Preference<Data?>) {
    guard let data = try? JSONEncoder().encode(sites) else { return }
    preference.set(data)
  }
}
