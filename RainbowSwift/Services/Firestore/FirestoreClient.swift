import Foundation

// src/features/placements/surfaces/stores/surfaceStore.ts:32-49;
// src/features/placements/stores/placementsStore.ts:62-73.
struct FirestoreClient {
  private let base = "https://firestore.googleapis.com/v1/projects/rainbow-me/databases/(default)/documents"

  func document(_ path: String, force: Bool = false) async throws -> [String: Any] {
    let isSurface = path.hasPrefix("surfaces/")
    let staleTime: TimeInterval = isSurface ? 600 : 900
    let cacheTime: TimeInterval = isSurface ? 900 : 172_800
    let cacheKey = "firestore.read.\(path)"
    let defaults = UserDefaults.standard
    let timestamp = defaults.double(forKey: cacheKey + ".timestamp")
    let age = Date().timeIntervalSince1970 - timestamp
    let cached = age >= 0 && age < cacheTime ? defaults.data(forKey: cacheKey) : nil
    if !force, age < staleTime, let cached,
       let fields = try? JSONSerialization.jsonObject(with: cached) as? [String: Any] { return fields }
    do {
      guard let url = URL(string: "\(base)/\(path)") else { throw URLError(.badURL) }
      let request = URLRequest(url: url, cachePolicy: force ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy)
      let (data, _) = try await QueryRetry.run {
        let fetched = try await URLSession.shared.data(for: request)
        guard (fetched.1 as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return fetched
      }
      guard let document = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let raw = document["fields"] as? [String: Any] else { throw URLError(.badServerResponse) }
      let decoded = Self.fields(raw)
      let encoded = try JSONSerialization.data(withJSONObject: decoded)
      defaults.set(encoded, forKey: cacheKey)
      defaults.set(Date().timeIntervalSince1970, forKey: cacheKey + ".timestamp")
      return decoded
    } catch {
      if let cached, let fields = try? JSONSerialization.jsonObject(with: cached) as? [String: Any] { return fields }
      throw error
    }
  }

  private static func fields(_ fields: [String: Any]) -> [String: Any] {
    fields.compactMapValues { value($0) }
  }

  private static func value(_ raw: Any) -> Any? {
    guard let raw = raw as? [String: Any] else { return nil }
    if let string = raw["stringValue"] as? String { return string }
    if let string = raw["timestampValue"] as? String { return string }
    if let bool = raw["booleanValue"] as? Bool { return bool }
    if let number = raw["integerValue"] as? String { return Int(number) }
    if let number = raw["doubleValue"] as? Double { return number }
    if raw["nullValue"] != nil { return NSNull() }
    if let map = raw["mapValue"] as? [String: Any] { return fields(map["fields"] as? [String: Any] ?? [:]) }
    if let array = raw["arrayValue"] as? [String: Any] { return (array["values"] as? [Any] ?? []).compactMap { value($0) } }
    return nil
  }
}
