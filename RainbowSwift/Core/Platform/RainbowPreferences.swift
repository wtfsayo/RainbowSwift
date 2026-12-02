// Port of src/model/preferences.ts:9-154.
import Foundation

// Prefixed so they don't shadow SwiftUI's PreferenceKey protocol.
enum RainbowPreferenceKey: String { case hidden, showcase, profile }
enum RainbowPreferenceAction: String { case `init`, update, remove, wipe }

actor RainbowPreferences {
  static let shared = RainbowPreferences()
  private let endpoint = URL(string: "https://api.rainbow.me")!

  private struct IDs: Decodable { let ids: [String] }
  private struct Response: Decodable {
    let success: Bool
    let reason: String?
    let data: [String: IDs]?

    private enum CodingKeys: String, CodingKey { case success, reason, data }
    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      success = try container.decode(Bool.self, forKey: .success)
      reason = try container.decodeIfPresent(String.self, forKey: .reason)
      data = try? container.decode([String: IDs].self, forKey: .data)
    }
  }
  private struct PostBody: Encodable {
    let message: String
    let signature: String
    let signature2: String
  }
  struct Profile: Encodable {
    let accountColor: String
    let accountSymbol: String?
    enum CodingKeys: String, CodingKey { case accountColor, accountSymbol }
    func encode(to encoder: Encoder) throws {
      var container = encoder.container(keyedBy: CodingKeys.self)
      try container.encode(accountColor, forKey: .accountColor)
      try container.encode(accountSymbol, forKey: .accountSymbol)
    }
  }
  private enum Failure: Error { case http(Int), unsuccessful(String?), missingData, invalidEncoding }

  private func request(_ key: RainbowPreferenceKey) -> URLRequest {
    var request = URLRequest(url: endpoint.appendingPathComponent(key.rawValue), timeoutInterval: 30)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    return request
  }

  private func response(_ request: URLRequest) async throws -> Response {
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw Failure.invalidEncoding }
    guard (200..<300).contains(http.statusCode) else { throw Failure.http(http.statusCode) }
    let decoded = try JSONDecoder().decode(Response.self, from: data)
    Log.debug("[preferences]: RESPONSE success=\(decoded.success) reason=\(decoded.reason ?? "")")
    return decoded
  }

  /// preferences.ts:130-152 returns null on any GET failure or `success: false`, and
  /// tokenPreferences.ts:45-61 / useHiddenTokens.ts:27-29 treat null as an empty id list.
  func ids(_ key: RainbowPreferenceKey, address: String) async -> [String] {
    do {
      var request = request(key)
      guard var components = URLComponents(url: request.url!, resolvingAgainstBaseURL: false) else { throw Failure.invalidEncoding }
      components.queryItems = [URLQueryItem(name: "address", value: address)]
      guard let url = components.url else { throw Failure.invalidEncoding }
      request.url = url
      let result = try await response(request)
      guard result.success else { return [] }
      return result.data?[key.rawValue]?.ids ?? []
    } catch {
      Log.error("[preferences]: Preferences API failed to get preference key=\(key.rawValue): \(error.localizedDescription)")
      return []
    }
  }

  func set(_ action: RainbowPreferenceAction, _ key: RainbowPreferenceKey, address: String, ids: [String]) async throws -> Bool {
    try await setValue(action, key, address: address, value: action == .wipe ? nil : ids)
  }

  func setProfile(_ action: RainbowPreferenceAction, address: String, profile: Profile?) async throws -> Bool {
    try await setValue(action, .profile, address: address, value: profile)
  }

  private func setValue<Value: Encodable>(_ action: RainbowPreferenceAction, _ key: RainbowPreferenceKey, address: String, value: Value?) async throws -> Bool {
    do {
      let signature = try await SigningWallet.shared.signature(for: address)
      // Keep JSON.stringify property order for the signed message.
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.withoutEscapingSlashes]
      func json<T: Encodable>(_ value: T) throws -> String {
        guard let result = String(data: try encoder.encode(value), encoding: .utf8) else { throw Failure.invalidEncoding }
        return result
      }
      let valueField = try value.map { ",\"value\":" + (try json($0)) } ?? ""
      let message = "{\"action\":\(try json(action.rawValue)),\"address\":\(try json(address)),\"key\":\(try json(key.rawValue))\(valueField)}"
      let signature2 = try await SigningWallet.shared.sign(message)
      Log.debug("[preferences]: SENDING \(message)")
      var request = request(key)
      request.httpMethod = "POST"
      request.httpBody = try encoder.encode(PostBody(message: message, signature: signature, signature2: signature2))
      let result = try await response(request)
      guard result.success else { throw Failure.unsuccessful(result.reason) }
      return true
    } catch {
      Log.error("[preferences]: Preferences API failed to set preference key=\(key.rawValue): \(error.localizedDescription)")
      throw error
    }
  }
}
