// Port of src/handlers/deeplinks.ts:73-94,272-276
import Foundation

enum DeepLinks {
  static func walletConnectURI(from url: URL) -> String? {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let scheme = components.scheme?.lowercased() else { return nil }
    if scheme == "wc" { return url.absoluteString }
    let action: String?
    switch scheme {
    case "rainbow": action = components.host
    case "https": action = components.path.split(separator: "/").first.map(String.init)
    default: return nil
    }
    guard action == "wc" else { return nil }
    return components.queryItems?.first(where: { $0.name == "uri" })?.value
  }
}
