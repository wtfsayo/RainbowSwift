import Foundation
import Observation
import WebKit

struct BrowserSite: Codable, Identifiable, Hashable {
  var name: String
  var url: String
  var image: String?
  var id: String { url }
}

@Observable
final class BrowserTab: Identifiable {
  let id = UUID()
  let webView: WKWebView
  var isHome = true
  var title = ""
  var url: URL?
  var canGoBack = false
  var canGoForward = false
  var isLoading = false
  var progress: Double = 0
  var error: String?

  init() {
    let configuration = WKWebViewConfiguration()
    DappProvider.shared.install(on: configuration)
    webView = WKWebView(frame: .zero, configuration: configuration)
    DappProvider.shared.register(webView)
  }
}

@Observable
final class BrowserStore {
  var tabs: [BrowserTab]
  var activeID: UUID
  var favorites: [BrowserSite] { didSet { save(favorites, key: "browserFavorites") } }
  var recents: [BrowserSite] { didSet { save(recents, key: "browserRecents") } }
  var trending: [BrowserSite] = []
  let requestQueue = DappProvider.shared.queue

  init() {
    let tab = BrowserTab()
    tabs = [tab]
    activeID = tab.id
    favorites = Self.load("browserFavorites")
    recents = Self.load("browserRecents")
  }

  var active: BrowserTab { tabs.first(where: { $0.id == activeID }) ?? tabs[0] }

  func newTab() {
    let tab = BrowserTab()
    tabs.append(tab)
    activeID = tab.id
  }

  func closeTab(_ id: UUID) {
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
      var components = URLComponents(string: "https://www.google.com/search")!
      components.queryItems = [URLQueryItem(name: "q", value: text)]
      url = components.url
    }
    guard let url else { return }
    active.isHome = false
    active.error = nil
    active.url = url
    active.webView.load(URLRequest(url: url))
  }

  func record(url: URL, title: String?) {
    guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
    let site = BrowserSite(name: title.flatMap { $0.isEmpty ? nil : $0 } ?? url.host ?? url.absoluteString, url: url.absoluteString, image: nil)
    recents.removeAll { $0.url == site.url }
    recents.insert(site, at: 0)
    if recents.count > 1000 { recents.removeLast(recents.count - 1000) }
  }

  func toggleFavorite(_ site: BrowserSite) {
    if favorites.contains(where: { $0.url == site.url }) { favorites.removeAll { $0.url == site.url } }
    else { favorites.append(site) }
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
      let apps = response.data?.dApps ?? []
      trending = Array(apps.compactMap { $0 }.filter { $0.status?.lowercased() != "scam" }.prefix(8)).map {
        BrowserSite(name: $0.name, url: $0.url, image: $0.iconURL)
      }
    } catch { return }
  }

  private static func load(_ key: String) -> [BrowserSite] {
    guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
    return (try? JSONDecoder().decode([BrowserSite].self, from: data)) ?? []
  }

  private func save(_ sites: [BrowserSite], key: String) {
    guard let data = try? JSONEncoder().encode(sites) else { return }
    UserDefaults.standard.set(data, forKey: key)
  }
}
